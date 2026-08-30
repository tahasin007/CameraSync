import '../entities/batch.dart';
import '../entities/upload_status.dart';

abstract interface class BatchRepository {
  Stream<List<Batch>> watchAll();
  Future<List<Batch>> getAll();
  Future<List<Batch>> getRetryable();
  Future<Batch?> claimNextRetryable();
  Future<Batch?> claimBatch(String id);
  Future<void> markRetryableAsNoInternet();
  Future<Batch> createBatch(List<String> localPaths);
  Future<void> updateStatus(
    String id,
    UploadStatus status, {
    bool recordAttempt = false,
  });
  Future<void> recoverInterruptedUploads({required Duration olderThan});
}
