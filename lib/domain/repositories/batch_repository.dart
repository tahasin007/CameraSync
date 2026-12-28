import '../entities/batch.dart';
import '../entities/upload_status.dart';

abstract interface class BatchRepository {
  Stream<List<Batch>> watchAll();

  /// Newest first.
  Future<List<Batch>> getAll();

  /// Oldest first, so batches upload in the order they were created.
  Future<List<Batch>> getRetryable();

  Future<Batch> createBatch(List<String> localPaths);

  /// Marks a waiting batch as uploading. Returns null if it is not waiting,
  /// for example because the background worker already has it.
  Future<Batch?> claimBatch(String id);

  /// Shows that a claimed batch is still being uploaded.
  Future<void> renewClaim(String id);

  Future<void> updateStatus(String id, UploadStatus status);

  /// Marks waiting batches as offline, or only [id] when given.
  Future<void> markWaitingAsNoInternet({String? id});

  /// Requeues uploads whose claim is older than [olderThan]. Returns true if
  /// other uploads still hold a valid claim.
  Future<bool> recoverInterruptedUploads({required Duration olderThan});

  Future<void> deleteUploaded();
}
