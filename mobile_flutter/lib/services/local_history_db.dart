import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../models/field_observation.dart';

class LocalHistoryDb {
  LocalHistoryDb({this.dbPathOverride});

  static const _dbName = 'fungi_colombia_history.db';
  static const _table = 'observations';
  static const _settingsTable = 'app_settings';
  static const _consentKey = 'contribution_consent';

  final String? dbPathOverride;
  Database? _db;

  Future<Database> _getDb() async {
    if (_db != null) return _db!;
    if (Platform.isWindows || Platform.isLinux) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final path = dbPathOverride ?? p.join(await getDatabasesPath(), _dbName);
    _db = await openDatabase(
      path,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_table (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            created_at TEXT NOT NULL,
            image_path TEXT NOT NULL,
            predicted_species TEXT NOT NULL,
            confirmed_species TEXT,
            confidence REAL NOT NULL,
            is_unknown INTEGER NOT NULL,
            biosecurity_alert INTEGER NOT NULL,
            notes TEXT NOT NULL,
            contribution_consent INTEGER NOT NULL DEFAULT 0,
            sync_status TEXT NOT NULL DEFAULT 'local_only',
            latitude REAL,
            longitude REAL
          )
        ''');
        await db.execute('''
          CREATE TABLE $_settingsTable (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE $_table ADD COLUMN confirmed_species TEXT');
          await db.execute(
            'ALTER TABLE $_table ADD COLUMN contribution_consent INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute(
            "ALTER TABLE $_table ADD COLUMN sync_status TEXT NOT NULL DEFAULT 'local_only'",
          );
          await db.execute('''
            CREATE TABLE IF NOT EXISTS $_settingsTable (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');
        }
      },
    );
    return _db!;
  }

  /// Returns `null` if the user has not answered the initial onboarding consent yet.
  Future<bool?> getContributionConsent() async {
    final db = await _getDb();
    final rows = await db.query(
      _settingsTable,
      where: 'key = ?',
      whereArgs: [_consentKey],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] == '1';
  }

  Future<void> setContributionConsent(bool allow) async {
    final db = await _getDb();
    await db.insert(
      _settingsTable,
      {'key': _consentKey, 'value': allow ? '1' : '0'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> insert(FieldObservation obs) async {
    final db = await _getDb();
    return db.insert(_table, obs.toMap());
  }

  Future<List<FieldObservation>> getAll() async {
    final db = await _getDb();
    final rows = await db.query(_table, orderBy: 'id DESC');
    return rows.map(FieldObservation.fromMap).toList(growable: false);
  }

  Future<void> markAsExported(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await _getDb();
    final placeholders = List.filled(ids.length, '?').join(',');
    await db.rawUpdate(
      "UPDATE $_table SET sync_status = 'exported' WHERE id IN ($placeholders)",
      ids,
    );
  }

  Future<void> markAsSynced(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await _getDb();
    final placeholders = List.filled(ids.length, '?').join(',');
    await db.rawUpdate(
      "UPDATE $_table SET sync_status = 'synced' WHERE id IN ($placeholders)",
      ids,
    );
  }

  Future<int> deleteById(int id) async {
    final db = await _getDb();
    return db.delete(_table, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  static String slugifySpecies(String label) {
    return label
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  static String toCsv(List<FieldObservation> items) {
    final buf = StringBuffer();
    buf.writeln(
      'id,created_at,predicted_species,confirmed_species,confidence,is_unknown,biosecurity_alert,contribution_consent,sync_status,latitude,longitude,notes,image_path',
    );
    for (final o in items) {
      final safeNotes = o.notes.replaceAll('"', '""');
      final safePath = o.imagePath.replaceAll('"', '""');
      final safeConf = (o.confirmedSpecies ?? '').replaceAll('"', '""');
      buf.writeln(
        '${o.id ?? ""},${o.createdAtIso},"${o.predictedSpecies}","$safeConf",${o.confidence.toStringAsFixed(4)},'
        '${o.isUnknown},${o.biosecurityAlert},${o.contributionConsent},${o.syncStatus},${o.latitude ?? ""},${o.longitude ?? ""},"$safeNotes","$safePath"',
      );
    }
    return buf.toString();
  }

  /// Packages consented field photos into a Colab-ready ZIP:
  /// - `manifest.csv`
  /// - `images/<species_slug>/<filename>.jpg`
  static List<int> buildTrainingDatasetZipBytes(List<FieldObservation> items) {
    final consented = items.where((o) => o.contributionConsent).toList();
    final archive = Archive();
    final manifest = StringBuffer();
    manifest.writeln(
      'species_slug,label,predicted_species,confidence,is_unknown,created_at,latitude,longitude,local_path',
    );

    for (final o in consented) {
      final file = File(o.imagePath);
      if (!file.existsSync()) continue;
      final bytes = file.readAsBytesSync();
      final label = o.effectiveSpeciesLabel;
      final slug = slugifySpecies(label);
      final filename = p.basename(o.imagePath);
      final relPath = 'images/$slug/$filename';

      archive.addFile(ArchiveFile(relPath, bytes.length, bytes));
      manifest.writeln(
        '$slug,"$label","${o.predictedSpecies}",${o.confidence.toStringAsFixed(4)},'
        '${o.isUnknown},${o.createdAtIso},${o.latitude ?? ""},${o.longitude ?? ""},$relPath',
      );
    }

    final manifestBytes = utf8.encode(manifest.toString());
    archive.addFile(
      ArchiveFile('manifest.csv', manifestBytes.length, manifestBytes),
    );
    return ZipEncoder().encode(archive);
  }
}
