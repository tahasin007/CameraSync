import '../entities/upload_result.dart';

abstract interface class SyncRepository {
  Stream<SyncProgress> get progress;
  Stream<SyncActivity> get activity;
  Future<void> syncPending();
  Future<void> syncBatch(String batchId);
}
