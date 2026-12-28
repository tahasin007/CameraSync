import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

typedef DatabaseOpener = Future<Database> Function(OpenDatabaseOptions options);

class AppDatabase {
  AppDatabase({DatabaseOpener? open}) : _openWith = open ?? _openOnDevice;

  final DatabaseOpener _openWith;
  Database? _database;
  Future<Database>? _opening;

  Future<Database> get database async {
    final current = _database;
    if (current != null && current.isOpen) return current;
    final inProgress = _opening;
    if (inProgress != null) return inProgress;
    final future = _openWith(_options());
    _opening = future;
    try {
      return _database = await future;
    } finally {
      _opening = null;
    }
  }

  static Future<Database> _openOnDevice(OpenDatabaseOptions options) async =>
      databaseFactory.openDatabase(
        p.join(await getDatabasesPath(), 'camera_sync.db'),
        options: options,
      );

  static OpenDatabaseOptions _options() => OpenDatabaseOptions(
    version: 1,
    // The app and the background worker share one connection. In debug builds,
    // sqflite would otherwise undo the app's open transaction when the worker
    // connects.
    rollbackActiveTransactionOnOpen: false,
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
