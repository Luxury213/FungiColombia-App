import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'local_history_db.dart';

class SyncReport {
  const SyncReport({
    required this.uploaded,
    required this.failed,
    required this.message,
  });

  final int uploaded;
  final int failed;
  final String message;
}

/// Optional offline-to-cloud sync service for consented field contributions.
/// Configure at build time via:
/// `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
class DatasetSyncService {
  DatasetSyncService({
    this.supabaseUrl = const String.fromEnvironment('SUPABASE_URL'),
    this.supabaseAnonKey = const String.fromEnvironment('SUPABASE_ANON_KEY'),
    this.bucketName = 'fungi-contributions',
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String supabaseUrl;
  final String supabaseAnonKey;
  final String bucketName;
  final http.Client _client;
  bool _isSyncing = false;

  bool get isConfigured =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  bool get isSyncing => _isSyncing;

  /// Silent background sync triggered automatically when connectivity is available.
  Future<int> syncPendingSilently(LocalHistoryDb db) async {
    if (!isConfigured || _isSyncing) return 0;
    try {
      final report = await syncPending(db);
      return report.uploaded;
    } catch (_) {
      return 0;
    }
  }

  Future<SyncReport> syncPending(LocalHistoryDb db) async {
    if (_isSyncing) {
      return const SyncReport(
        uploaded: 0,
        failed: 0,
        message: 'Sincronización en curso.',
      );
    }
    if (!isConfigured) {
      return const SyncReport(
        uploaded: 0,
        failed: 0,
        message:
            'Sincronización en la nube aún no activada. Usa "Aportes ZIP" para exportar tus fotos ahora.',
      );
    }

    _isSyncing = true;
    try {
      final all = await db.getAll();
      final pending = all
          .where(
            (o) => o.contributionConsent && o.syncStatus == 'pending_upload',
          )
          .toList(growable: false);

      if (pending.isEmpty) {
        return const SyncReport(
          uploaded: 0,
          failed: 0,
          message: 'No hay aportes pendientes por subir.',
        );
      }

      final baseUrl = supabaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
      final syncedIds = <int>[];
      var failed = 0;

      for (final obs in pending) {
        final file = File(obs.imagePath);
        if (!file.existsSync()) {
          failed += 1;
          continue;
        }

        try {
          final slug = LocalHistoryDb.slugifySpecies(obs.effectiveSpeciesLabel);
          final objectPath = '$slug/${p.basename(obs.imagePath)}';
          final uploadUri = Uri.parse(
            '$baseUrl/storage/v1/object/$bucketName/$objectPath',
          );
          final bytes = await file.readAsBytes();

          final uploadRes = await _client
              .post(
                uploadUri,
                headers: {
                  'apikey': supabaseAnonKey,
                  'Authorization': 'Bearer $supabaseAnonKey',
                  'Content-Type': 'image/jpeg',
                  'x-upsert': 'true',
                },
                body: bytes,
              )
              .timeout(const Duration(seconds: 25));

          if (uploadRes.statusCode < 200 || uploadRes.statusCode >= 300) {
            failed += 1;
            continue;
          }

          final rowUri = Uri.parse('$baseUrl/rest/v1/contributions');
          final rowRes = await _client
              .post(
                rowUri,
                headers: {
                  'apikey': supabaseAnonKey,
                  'Authorization': 'Bearer $supabaseAnonKey',
                  'Content-Type': 'application/json',
                  'Prefer': 'return=minimal',
                },
                body: jsonEncode({
                  'predicted_species': obs.predictedSpecies,
                  'confirmed_species': obs.effectiveSpeciesLabel,
                  'confidence': obs.confidence,
                  'is_unknown': obs.isUnknown,
                  'biosecurity_alert': obs.biosecurityAlert,
                  'latitude': obs.latitude,
                  'longitude': obs.longitude,
                  'storage_path': objectPath,
                  'review_status': 'pending',
                }),
              )
              .timeout(const Duration(seconds: 15));

          if (rowRes.statusCode >= 200 && rowRes.statusCode < 300) {
            if (obs.id != null) syncedIds.add(obs.id!);
          } else {
            failed += 1;
          }
        } catch (_) {
          failed += 1;
        }
      }

      if (syncedIds.isNotEmpty) {
        await db.markAsSynced(syncedIds);
      }

      return SyncReport(
        uploaded: syncedIds.length,
        failed: failed,
        message: failed == 0
            ? 'Se subieron ${syncedIds.length} aportes correctamente para revisión.'
            : 'Subidos: ${syncedIds.length}. Pendientes por error de red: $failed.',
      );
    } finally {
      _isSyncing = false;
    }
  }
}
