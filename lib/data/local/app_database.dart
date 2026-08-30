import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  Database? _database;
  Future<Database>? _opening;

  Future<Database> get database async {
    final current = _database;
    if (current != null && current.isOpen) return current;
    final inProgress = _opening;
    if (inProgress != null) return inProgress;
    final future = _open();
    _opening = future;
    try {
      return _database = await future;
    } finally {
      _opening = null;
    }
  }

  Future<Database> _open() async => openDatabase(
    p.join(await getDatabasesPath(), 'camera_sync.db'),
    version: 1,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: (db, version) async {
      await db.execute('''CREATE TABLE batches(
            id TEXT PRIMARY KEY, created_at TEXT NOT NULL, status TEXT NOT NULL,
            last_attempt_at TEXT, retry_count INTEGER NOT NULL DEFAULT 0)''');
      await db.execute('''CREATE TABLE batch_images(
            id TEXT PRIMARY KEY, batch_id TEXT NOT NULL, local_path TEXT NOT NULL,
            created_at TEXT NOT NULL,
            FOREIGN KEY(batch_id) REFERENCES batches(id) ON DELETE CASCADE)''');
      await db.execute(
        'CREATE INDEX batch_images_batch_id ON batch_images(batch_id)',
      );
    },
  );

  void invalidate() => _database = null;
}
