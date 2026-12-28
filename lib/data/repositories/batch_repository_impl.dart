import 'dart:async';
import 'dart:developer' as developer;

import 'package:sqflite/sqflite.dart' hide Batch;
import 'package:uuid/uuid.dart';

import '../../domain/entities/batch.dart';
import '../../domain/entities/batch_image.dart';
import '../../domain/entities/upload_status.dart';
import '../../domain/repositories/batch_repository.dart';
import '../local/app_database.dart';
import '../local/queue_change_bus.dart';

class BatchRepositoryImpl implements BatchRepository {
  BatchRepositoryImpl(this._database, this._bus);
  final AppDatabase _database;
  final QueueChangeBus _bus;
  final _uuid = const Uuid();

  static final List<String> _retryableValues = [
    for (final status in UploadStatus.values)
      if (status.isRetryable) status.databaseValue,
  ];
  static final String _isRetryable =
      'status IN (${List.filled(_retryableValues.length, '?').join(',')})';

  @override
  Stream<List<Batch>> watchAll() {
    StreamSubscription<void>? subscription;
    late StreamController<List<Batch>> controller;
    Future<void> load() async {
      try {
        final batches = await getAll();
        if (!controller.isClosed) controller.add(batches);
      } catch (error, stackTrace) {
        developer.log(
          'Unable to observe upload queue',
          name: 'CameraSync.BatchRepository',
          error: error,
          stackTrace: stackTrace,
        );
        if (!controller.isClosed) controller.addError(error, stackTrace);
      }
    }

    controller = StreamController<List<Batch>>(
      onListen: () {
        unawaited(load());
        subscription = _bus.changes.listen((_) => unawaited(load()));
      },
      onCancel: () => subscription?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<List<Batch>> getAll() => _withDatabaseRetry((db) async {
    // One transaction keeps the two reads consistent with each other.
    final (rows, imageRows) = await db.transaction(
      (txn) async => (
        await txn.query('batches', orderBy: 'created_at DESC'),
        await txn.query('batch_images', orderBy: 'created_at, rowid'),
      ),
    );
    final imagesByBatch = <String, List<Map<String, Object?>>>{};
    for (final image in imageRows) {
      imagesByBatch
          .putIfAbsent(image['batch_id']! as String, () => [])
          .add(image);
    }
    return [
      for (final row in rows) _mapBatch(row, imagesByBatch[row['id']] ?? []),
    ];
  });

  @override
  Future<List<Batch>> getRetryable() async => [
    for (final batch in (await getAll()).reversed)
      if (batch.status.isRetryable) batch,
  ];

  @override
  Future<Batch> createBatch(List<String> localPaths) async {
    if (localPaths.isEmpty) {
      throw ArgumentError('A batch needs at least one image.');
    }
    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    final images = [
      for (final path in localPaths)
        BatchImage(
          id: _uuid.v4(),
          batchId: id,
          localPath: path,
          createdAt: now,
        ),
    ];
    await _withDatabaseRetry(
      (db) => db.transaction((txn) async {
        await txn.insert('batches', {
          'id': id,
          'created_at': now.toIso8601String(),
          'status': UploadStatus.pending.databaseValue,
          'retry_count': 0,
        });
        for (final image in images) {
          await txn.insert('batch_images', {
            'id': image.id,
            'batch_id': id,
            'local_path': image.localPath,
            'created_at': now.toIso8601String(),
          });
        }
      }),
    );
    _bus.notify();
    return Batch(
      id: id,
      createdAt: now,
      status: UploadStatus.pending,
      retryCount: 0,
      images: images,
    );
  }

  @override
  Future<Batch?> claimBatch(String id) async {
    final claimed = await _withDatabaseRetry(
      (db) => db.transaction((txn) async {
        final updated = await txn.rawUpdate(
          'UPDATE batches SET status = ?, last_attempt_at = ?, '
          'retry_count = retry_count + 1 WHERE id = ? AND $_isRetryable',
          [
            UploadStatus.uploading.databaseValue,
            _now(),
            id,
            ..._retryableValues,
          ],
        );
        if (updated != 1) return null;
        final rows = await txn.query(
          'batches',
          where: 'id = ?',
          whereArgs: [id],
        );
        final images = await txn.query(
          'batch_images',
          where: 'batch_id = ?',
          whereArgs: [id],
          orderBy: 'created_at, rowid',
        );
        return _mapBatch(rows.single, images);
      }),
    );
    if (claimed != null) _bus.notify();
    return claimed;
  }

  @override
  Future<void> renewClaim(String id) => _withDatabaseRetry(
    (db) => db.update(
      'batches',
      {'last_attempt_at': _now()},
      where: 'id = ? AND status = ?',
      whereArgs: [id, UploadStatus.uploading.databaseValue],
    ),
  );

  @override
  Future<void> updateStatus(String id, UploadStatus status) async {
    await _withDatabaseRetry(
      (db) => db.update(
        'batches',
        {'status': status.databaseValue},
        where: 'id = ?',
        whereArgs: [id],
      ),
    );
    _bus.notify();
  }

  @override
  Future<void> markWaitingAsNoInternet({String? id}) async {
    await _withDatabaseRetry(
      (db) => db.update(
        'batches',
        {'status': UploadStatus.failedNoInternet.databaseValue},
        where: id == null ? _isRetryable : '$_isRetryable AND id = ?',
        whereArgs: [..._retryableValues, ?id],
      ),
    );
    _bus.notify();
  }

  @override
  Future<bool> recoverInterruptedUploads({required Duration olderThan}) async {
    final cutoff = DateTime.now().toUtc().subtract(olderThan).toIso8601String();
    final uploading = UploadStatus.uploading.databaseValue;
    final (recovered, remaining) = await _withDatabaseRetry(
      (db) => db.transaction((txn) async {
        final recovered = await txn.update(
          'batches',
          {'status': UploadStatus.pending.databaseValue},
          where:
              'status = ? AND (last_attempt_at IS NULL OR last_attempt_at < ?)',
          whereArgs: [uploading, cutoff],
        );
        final remaining = await txn.query(
          'batches',
          columns: ['id'],
          where: 'status = ?',
          whereArgs: [uploading],
        );
        return (recovered, remaining.length);
      }),
    );
    if (recovered > 0) _bus.notify();
    return remaining > 0;
  }

  @override
  Future<void> deleteUploaded() async {
    await _withDatabaseRetry(
      (db) => db.delete(
        'batches',
        where: 'status = ?',
        whereArgs: [UploadStatus.uploaded.databaseValue],
      ),
    );
    _bus.notify();
  }

  static String _now() => DateTime.now().toUtc().toIso8601String();

  Future<T> _withDatabaseRetry<T>(
    Future<T> Function(Database db) operation,
  ) async {
    try {
      return await operation(await _database.database);
    } on DatabaseException catch (error, stackTrace) {
      if (!error.isDatabaseClosedError()) rethrow;
      developer.log(
        'SQLite handle was closed by another engine; reopening once',
        name: 'CameraSync.Database',
        error: error,
        stackTrace: stackTrace,
      );
      _database.invalidate();
      return operation(await _database.database);
    }
  }

  Batch _mapBatch(
    Map<String, Object?> row,
    List<Map<String, Object?>> images,
  ) => Batch(
    id: row['id']! as String,
    createdAt: DateTime.parse(row['created_at']! as String),
    status: UploadStatus.fromDatabase(row['status']! as String),
    lastAttemptAt: row['last_attempt_at'] == null
        ? null
        : DateTime.parse(row['last_attempt_at']! as String),
    retryCount: row['retry_count']! as int,
    images: [
      for (final image in images)
        BatchImage(
          id: image['id']! as String,
          batchId: image['batch_id']! as String,
          localPath: image['local_path']! as String,
          createdAt: DateTime.parse(image['created_at']! as String),
        ),
    ],
  );
}
