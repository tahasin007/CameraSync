import 'dart:async';
import 'dart:io';

import 'package:workmanager/workmanager.dart';

import '../../domain/entities/batch.dart';
import '../../domain/entities/upload_result.dart';
import '../../domain/entities/upload_status.dart';
import '../../domain/repositories/batch_repository.dart';
import '../../domain/repositories/connectivity_repository.dart';
import '../../domain/repositories/sync_repository.dart';
import '../services/mock_api_service.dart';

class SyncCoordinator implements SyncRepository {
  SyncCoordinator(this._batches, this._connectivity, this._api);
  final BatchRepository _batches;
  final ConnectivityRepository _connectivity;
  final MockApiService _api;
  Future<void> _syncQueue = Future<void>.value();
  final _progress = StreamController<SyncProgress>.broadcast();

  @override
  Stream<SyncProgress> get progress => _progress.stream;

  @override
  Future<void> syncPending() => _queued(() async {
    if (!await _connectivity.isConnected) {
      await _batches.markRetryableAsNoInternet();
      await _scheduleRetry();
      return;
    }
    while (true) {
      final batch = await _batches.claimNextRetryable();
      if (batch == null) return;
      await _upload(batch);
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
    if (batch != null) await _upload(batch);
  });

  Future<void> _queued(Future<void> Function() action) {
    final next = _syncQueue.then((_) => action());
    _syncQueue = next.catchError((Object _) {});
    return next;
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

  Future<void> _scheduleRetry() async {
    await Workmanager().registerOneOffTask(
      'camera-sync-retry',
      'cameraSyncPendingUploads',
      initialDelay: const Duration(minutes: 1),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
  }
}
