import 'dart:async';
import 'dart:io';

import '../../domain/entities/batch.dart';
import '../../domain/entities/upload_result.dart';
import '../../domain/entities/upload_status.dart';
import '../../domain/repositories/batch_repository.dart';
import '../../domain/repositories/connectivity_repository.dart';
import '../../domain/repositories/sync_repository.dart';
import '../../domain/services/background_sync_scheduler.dart';
import '../services/mock_api_service.dart';

class SyncCoordinator implements SyncRepository {
  SyncCoordinator(
    this._batches,
    this._connectivity,
    this._api,
    this._scheduler,
  );
  final BatchRepository _batches;
  final ConnectivityRepository _connectivity;
  final MockApiService _api;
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
    if (!await _connectivity.isConnected) {
      await _batches.markRetryableAsNoInternet();
      await _scheduleRetry();
      return;
    }
    final candidates = await _batches.getRetryable();
    for (final candidate in candidates) {
      final batch = await _batches.claimBatch(candidate.id);
      if (batch != null) await _uploadSafely(batch);
    }
  });

  @override
  Future<void> syncBatch(String batchId) => _queued(() async {
    if (!await _connectivity.isConnected) {
      await _batches.updateStatus(batchId, UploadStatus.failedNoInternet);
      await _scheduleRetry();
      return;
    }
    final batch = await _batches.claimBatch(batchId);
    if (batch != null) await _uploadSafely(batch);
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

  Future<void> _uploadSafely(Batch batch) async {
    try {
      await _upload(batch);
    } catch (_) {
      await _batches.updateStatus(batch.id, UploadStatus.failedServerError);
      await _scheduleRetry();
    }
  }

  Future<void> _upload(Batch batch) async {
    _progress.add(
      SyncProgress(
        batchId: batch.id,
        completedImages: 0,
        totalImages: batch.images.length,
      ),
    );
    for (var index = 0; index < batch.images.length; index++) {
      if (!await _connectivity.isConnected) {
        await _batches.updateStatus(batch.id, UploadStatus.failedNoInternet);
        await _scheduleRetry();
        return;
      }
      final result = await _api.uploadImage(batch.images[index]);
      if (result == UploadResult.lowBandwidth) {
        await _batches.updateStatus(batch.id, UploadStatus.failedLowBandwidth);
        await _scheduleRetry();
        return;
      }
      if (result == UploadResult.serverError) {
        await _batches.updateStatus(batch.id, UploadStatus.failedServerError);
        await _scheduleRetry();
        return;
      }
      _progress.add(
        SyncProgress(
          batchId: batch.id,
          completedImages: index + 1,
          totalImages: batch.images.length,
        ),
      );
    }
    await _batches.updateStatus(batch.id, UploadStatus.uploaded);
    for (final image in batch.images) {
      try {
        final file = File(image.localPath);
        if (await file.exists()) await file.delete();
      } catch (_) {
        // Cleanup cannot roll back a successful upload.
      }
    }
  }

  Future<void> _scheduleRetry() => _scheduler.scheduleRetry();
}
