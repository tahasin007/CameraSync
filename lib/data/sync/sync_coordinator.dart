import 'dart:async';
import 'dart:developer' as developer;

import '../../domain/entities/batch.dart';
import '../../domain/entities/upload_result.dart';
import '../../domain/entities/upload_status.dart';
import '../../domain/repositories/batch_repository.dart';
import '../../domain/repositories/connectivity_repository.dart';
import '../../domain/repositories/photo_repository.dart';
import '../../domain/repositories/sync_repository.dart';
import '../../domain/services/background_sync_scheduler.dart';
import '../../domain/services/upload_service.dart';

/// Runs uploads one at a time and records the result of each batch.
class SyncCoordinator implements SyncRepository {
  SyncCoordinator(
    this._batches,
    this._photos,
    this._connectivity,
    this._uploads,
    this._scheduler,
  );

  /// An upload that has not renewed its claim for this long was interrupted.
  static const claimTimeout = Duration(minutes: 2);

  final BatchRepository _batches;
  final PhotoRepository _photos;
  final ConnectivityRepository _connectivity;
  final UploadService _uploads;
  final BackgroundSyncScheduler _scheduler;
  Future<void> _syncQueue = Future<void>.value();
  final _progress = StreamController<SyncProgress>.broadcast();
  final _activity = StreamController<SyncActivity>.broadcast();
  int _queuedOperations = 0;

  @override
  Stream<SyncProgress> get progress => _progress.stream;

  @override
  Stream<SyncActivity> get activity => _activity.stream;

  @override
  Future<void> syncPending() => _queued(() async {
    final othersUploading = await _batches.recoverInterruptedUploads(
      olderThan: claimTimeout,
    );
    // Check again later in case those uploads were interrupted too.
    if (othersUploading) await _scheduleRetry();

    if (!await _connectivity.isConnected) {
      await _batches.markWaitingAsNoInternet();
      await _scheduleRetry();
      return;
    }
    for (final candidate in await _batches.getRetryable()) {
      await _claimAndUpload(candidate.id);
    }
  });

  @override
  Future<void> syncBatch(String batchId) => _queued(() async {
    if (!await _connectivity.isConnected) {
      await _batches.markWaitingAsNoInternet(id: batchId);
      await _scheduleRetry();
      return;
    }
    await _claimAndUpload(batchId);
  });

  Future<void> _queued(Future<void> Function() action) {
    _queuedOperations++;
    if (_queuedOperations == 1) _activity.add(const SyncActivity(active: true));
    final next = _syncQueue.then((_) => action()).whenComplete(() {
      _queuedOperations--;
      if (_queuedOperations == 0) {
        _activity.add(const SyncActivity(active: false));
      }
    });
    _syncQueue = next.catchError((Object _, StackTrace _) {});
    return next;
  }

  Future<void> _claimAndUpload(String batchId) async {
    final batch = await _batches.claimBatch(batchId);
    if (batch == null) return;

    UploadStatus status;
    try {
      status = await _upload(batch);
    } catch (error, stackTrace) {
      _log('Upload failed unexpectedly', error, stackTrace);
      status = UploadStatus.failedServerError;
    }
    await _batches.updateStatus(batch.id, status);

    if (status == UploadStatus.uploaded) {
      await _deletePhotos(batch);
    } else {
      await _scheduleRetry();
    }
  }

  Future<UploadStatus> _upload(Batch batch) async {
    final total = batch.images.length;
    _reportProgress(batch.id, 0, total);
    for (final (index, image) in batch.images.indexed) {
      if (!await _connectivity.isConnected) {
        return UploadStatus.failedNoInternet;
      }
      switch (await _uploads.uploadImage(image)) {
        case UploadResult.lowBandwidth:
          return UploadStatus.failedLowBandwidth;
        case UploadResult.serverError:
          return UploadStatus.failedServerError;
        case UploadResult.success:
          await _batches.renewClaim(batch.id);
          _reportProgress(batch.id, index + 1, total);
      }
    }
    return UploadStatus.uploaded;
  }

  void _reportProgress(String batchId, int completed, int total) =>
      _progress.add(
        SyncProgress(
          batchId: batchId,
          completedImages: completed,
          totalImages: total,
        ),
      );

  Future<void> _deletePhotos(Batch batch) async {
    for (final image in batch.images) {
      try {
        await _photos.delete(image.localPath);
      } catch (error, stackTrace) {
        // Cleanup cannot undo a successful upload.
        _log('Could not delete an uploaded photo', error, stackTrace);
      }
    }
  }

  Future<void> _scheduleRetry() async {
    try {
      await _scheduler.scheduleRetry();
    } catch (error, stackTrace) {
      // The batch stays queued, and the next sync will pick it up.
      _log('Could not schedule a background retry', error, stackTrace);
    }
  }

  void _log(String message, Object error, StackTrace stackTrace) =>
      developer.log(
        message,
        name: 'CameraSync.Sync',
        error: error,
        stackTrace: stackTrace,
      );
}
