import 'package:camera_sync/domain/entities/upload_status.dart';
import 'package:camera_sync/domain/entities/upload_result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('upload status database values round trip', () {
    for (final status in UploadStatus.values) {
      expect(UploadStatus.fromDatabase(status.databaseValue), status);
    }
  });
  test('uploaded is terminal while failure statuses are retryable', () {
    expect(UploadStatus.uploaded.isRetryable, isFalse);
    expect(UploadStatus.pending.isRetryable, isTrue);
    expect(UploadStatus.failedServerError.isRetryable, isTrue);
  });

  test('sync progress reports overall image completion', () {
    const progress = SyncProgress(
      batchId: 'batch',
      completedImages: 2,
      totalImages: 4,
    );
    expect(progress.fraction, .5);
  });
}
