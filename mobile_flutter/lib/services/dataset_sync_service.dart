import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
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

/// Offline-to-cloud sync service for consented field contributions.
/// Defaults to the FungiColombia Oracle Cloud FastAPI backend:
/// `https://fungicolombia.duckdns.org/api/v1/contributions`.
/// Can be overridden at build time via:
/// `--dart-define=API_BASE_URL=... --dart-define=APP_UPLOAD_TOKEN=...`
class DatasetSyncService {
  DatasetSyncService({
    this.apiBaseUrl = const String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'https://fungicolombia.duckdns.org',
    ),
    this.uploadToken = const String.fromEnvironment('APP_UPLOAD_TOKEN'),
    this.appVersion = const String.fromEnvironment(
      'APP_VERSION',
      defaultValue: '2.2.0',
    ),
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String apiBaseUrl;
  final String uploadToken;
  final String appVersion;
  final http.Client _client;
  bool _isSyncing = false;

  bool get isConfigured => apiBaseUrl.trim().isNotEmpty;

  bool get isSyncing => _isSyncing;

  static MediaType _mediaTypeForPath(String filePath) {
    final ext = p.extension(filePath).toLowerCase();
    if (ext == '.png') return MediaType('image', 'png');
    if (ext == '.webp') return MediaType('image', 'webp');
    return MediaType('image', 'jpeg');
  }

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

      final baseUrl = apiBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
      final uri = Uri.parse('$baseUrl/api/v1/contributions');
      final syncedIds = <int>[];
      var failed = 0;

      for (final obs in pending) {
        final file = File(obs.imagePath);
        if (!file.existsSync()) {
          failed += 1;
          continue;
        }

        try {
          final bytes = await file.readAsBytes();
          final request = http.MultipartRequest('POST', uri)
            ..fields['predicted_species'] = obs.predictedSpecies
            ..fields['confirmed_species'] = obs.effectiveSpeciesLabel
            ..fields['confidence'] = obs.confidence.toString()
            ..fields['is_unknown'] = obs.isUnknown ? 'true' : 'false'
            ..fields['biosecurity_alert'] =
                obs.biosecurityAlert ? 'true' : 'false'
            ..fields['app_version'] = appVersion;

          if (uploadToken.trim().isNotEmpty) {
            request.fields['upload_token'] = uploadToken.trim();
          }
          if (obs.latitude != null) {
            request.fields['latitude'] = obs.latitude!.toString();
          }
          if (obs.longitude != null) {
            request.fields['longitude'] = obs.longitude!.toString();
          }

          request.files.add(
            http.MultipartFile.fromBytes(
              'image',
              bytes,
              filename: p.basename(obs.imagePath),
              contentType: _mediaTypeForPath(obs.imagePath),
            ),
          );

          final streamed =
              await _client.send(request).timeout(const Duration(seconds: 25));
          await streamed.stream.drain<void>();

          if (streamed.statusCode >= 200 && streamed.statusCode < 300) {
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
