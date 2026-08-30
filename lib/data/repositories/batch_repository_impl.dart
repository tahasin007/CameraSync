import 'dart:async';
import 'dart:developer' as developer;

import 'package:sqflite/sqflite.dart' hide Batch;
import 'package:uuid/uuid.dart';

import '../../domain/entities/batch.dart';
import '../../domain/entities/batch_image.dart';
import '../../domain/entities/upload_status.dart';
import '../../domain/repositories/batch_repository.dart';
import '../local/app_database.dart';

class BatchRepositoryImpl implements BatchRepository {
  BatchRepositoryImpl(this._database);
  final AppDatabase _database;
  final _changes = StreamController<void>.broadcast();
  final _uuid = const Uuid();

  @override
  Stream<List<Batch>> watchAll() {
    StreamSubscription<void>? subscription;
    late StreamController<List<Batch>> controller;
    Future<void> load() async {
      try {
        controller.add(await getAll());
      } catch (error, stackTrace) {
        developer.log(
          'Unable to observe upload queue',
          name: 'CameraSync.BatchRepository',
          error: error,
          stackTrace: stackTrace,
        );
        controller.addError(error, stackTrace);
      }
    }

    controller = StreamController<List<Batch>>(
      onListen: () {
        unawaited(load());
        subscription = _changes.stream.listen((_) => unawaited(load()));
      },
      onCancel: () => subscription?.cancel(),
    );
    return controller.stream;
  }

  @override
  Future<List<Batch>> getAll() async {
    return _withDatabaseRetry((db) async {
      final rows = await db.query('batches', orderBy: 'created_at DESC');
      final result = <Batch>[];
      for (final row in rows) {
        final imageRows = await db.query(
          'batch_images',
          where: 'batch_id = ?',
          whereArgs: [row['id']],
          orderBy: 'created_at',
        );
        result.add(_mapBatch(row, imageRows));
      }
      return result;
    });
  }

  @override
  Future<List<Batch>> getRetryable() async =>
      (await getAll()).where((batch) => batch.status.isRetryable).toList();

  @override
  Future<Batch> createBatch(List<String> localPaths) async {
    if (localPaths.isEmpty) {
      throw ArgumentError('A batch needs at least one image.');
    }
    final id = _uuid.v4();
    final now = DateTime.now().toUtc();
    final images = localPaths
        .map(
          (path) => BatchImage(
            id: _uuid.v4(),
            batchId: id,
            localPath: path,
            createdAt: now,
          ),
        )
        .toList();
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
    _notifyChanged();
    return Batch(
      id: id,
      createdAt: now,
      status: UploadStatus.pending,
      retryCount: 0,
      images: images,
    );
  }

  @override
  Future<Batch?> claimNextRetryable() => _claim();

  @override
  Future<Batch?> claimBatch(String id) => _claim(id: id);

  Future<Batch?> _claim({String? id}) async {
    final now = DateTime.now().toUtc();
    final claimed = await _withDatabaseRetry(
      (db) => db.transaction((txn) async {
        final where = id == null
            ? 'status IN (?,?,?,?)'
            : 'id = ? AND status IN (?,?,?,?)';
        final args = <Object?>[
          ...?id == null ? null : [id],
          ..._retryableDatabaseValues,
        ];
        final rows = await txn.query(
          'batches',
          where: where,
          whereArgs: args,
          orderBy: 'created_at ASC',
          limit: 1,
        );
        if (rows.isEmpty) return null;
        final row = rows.first;
        final batchId = row['id']! as String;
        final updated = await txn.rawUpdate(
          'UPDATE batches SET status = ?, last_attempt_at = ?, retry_count = retry_count + 1 WHERE id = ? AND status IN (?,?,?,?)',
          [
            UploadStatus.uploading.databaseValue,
            now.toIso8601String(),
            batchId,
            ..._retryableDatabaseValues,
          ],
        );
        if (updated != 1) return null;
        final imageRows = await txn.query(
          'batch_images',
          where: 'batch_id = ?',
          whereArgs: [batchId],
          orderBy: 'created_at',
        );
        return _mapBatch({
          ...row,
          'status': UploadStatus.uploading.databaseValue,
          'last_attempt_at': now.toIso8601String(),
          'retry_count': (row['retry_count']! as int) + 1,
        }, imageRows);
      }),
    );
    if (claimed != null) _notifyChanged();
    return claimed;
  }

  @override
  Future<void> markRetryableAsNoInternet() async {
    await _withDatabaseRetry(
      (db) => db.rawUpdate(
        'UPDATE batches SET status = ? WHERE status IN (?,?,?,?)',
        [
          UploadStatus.failedNoInternet.databaseValue,
          ..._retryableDatabaseValues,
        ],
      ),
    );
    _notifyChanged();
  }

  @override
  Future<void> updateStatus(
    String id,
    UploadStatus status, {
    bool recordAttempt = false,
  }) async {
    await _withDatabaseRetry((db) async {
      if (recordAttempt) {
        final attemptedAt = DateTime.now().toUtc().toIso8601String();
        await db.rawUpdate(
          'UPDATE batches SET status = ?, last_attempt_at = ?, retry_count = retry_count + 1 WHERE id = ?',
          [status.databaseValue, attemptedAt, id],
        );
      } else {
        await db.update(
          'batches',
          {'status': status.databaseValue},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
    _notifyChanged();
  }

  @override
  Future<void> recoverInterruptedUploads({required Duration olderThan}) async {
    final cutoff = DateTime.now().toUtc().subtract(olderThan).toIso8601String();
    await _withDatabaseRetry(
      (db) => db.update(
        'batches',
        {'status': UploadStatus.pending.databaseValue},
        where:
            'status = ? AND (last_attempt_at IS NULL OR last_attempt_at < ?)',
        whereArgs: [UploadStatus.uploading.databaseValue, cutoff],
      ),
    );
    _notifyChanged();
  }

  static final List<String> _retryableDatabaseValues = [
    UploadStatus.pending.databaseValue,
    UploadStatus.failedNoInternet.databaseValue,
    UploadStatus.failedLowBandwidth.databaseValue,
    UploadStatus.failedServerError.databaseValue,
  ];

  void _notifyChanged() => _changes.add(null);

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
    images: images
        .map(
          (image) => BatchImage(
            id: image['id']! as String,
            batchId: image['batch_id']! as String,
            localPath: image['local_path']! as String,
            createdAt: DateTime.parse(image['created_at']! as String),
          ),
        )
        .toList(),
  );
}
