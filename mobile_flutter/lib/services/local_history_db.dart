import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/field_observation.dart';

class LocalHistoryDb {
  static const _dbName = 'fungi_colombia_history.db';
  static const _table = 'observations';
  Database? _db;

  Future<Database> _getDb() async {
    if (_db != null) return _db!;
    final dbDir = await getDatabasesPath();
    final path = p.join(dbDir, _dbName);
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_table (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            created_at TEXT NOT NULL,
            image_path TEXT NOT NULL,
            predicted_species TEXT NOT NULL,
            confidence REAL NOT NULL,
            is_unknown INTEGER NOT NULL,
            biosecurity_alert INTEGER NOT NULL,
            notes TEXT NOT NULL,
            latitude REAL,
            longitude REAL
          )
        ''');
      },
    );
    return _db!;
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

  Future<int> deleteById(int id) async {
    final db = await _getDb();
    return db.delete(_table, where: 'id = ?', whereArgs: [id]);
  }

  static String toCsv(List<FieldObservation> items) {
    final buf = StringBuffer();
    buf.writeln(
      'id,created_at,predicted_species,confidence,is_unknown,biosecurity_alert,latitude,longitude,notes,image_path',
    );
    for (final o in items) {
      final safeNotes = o.notes.replaceAll('"', '""');
      final safePath = o.imagePath.replaceAll('"', '""');
      buf.writeln(
        '${o.id ?? ""},${o.createdAtIso},"${o.predictedSpecies}",${o.confidence.toStringAsFixed(4)},'
        '${o.isUnknown},${o.biosecurityAlert},${o.latitude ?? ""},${o.longitude ?? ""},"$safeNotes","$safePath"',
      );
    }
    return buf.toString();
  }
}
