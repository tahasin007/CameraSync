import 'package:camera_sync/data/local/app_database.dart';
import 'package:camera_sync/data/local/queue_change_bus.dart';
import 'package:camera_sync/data/repositories/batch_repository_impl.dart';
import 'package:camera_sync/data/sync/sync_coordinator.dart';
import 'package:camera_sync/domain/entities/batch.dart';
import 'package:camera_sync/domain/entities/upload_result.dart';
import 'package:camera_sync/domain/entities/upload_status.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';

void main() {
  late AppDatabase database;
  late BatchRepositoryImpl batches;
  late FakePhotos photos;
  late FakeConnectivity connectivity;
  late FakeUploads uploads;
  late FakeScheduler scheduler;
  late SyncCoordinator sync;

  setUp(() {
    database = createTestDatabase();
    batches = BatchRepositoryImpl(database, QueueChangeBus());
    photos = FakePhotos();
    connectivity = FakeConnectivity();
    uploads = FakeUploads();
    scheduler = FakeScheduler();
    sync = SyncCoordinator(batches, photos, connectivity, uploads, scheduler);
  });
  tearDown(() async => (await database.database).close());

  Future<Batch> stored(String id) async =>
      (await batches.getAll()).singleWhere((batch) => batch.id == id);

  Future<void> setLastAttempt(
    String id,
    Duration ago,
  ) async => (await database.database).update(
    'batches',
    {'last_attempt_at': DateTime.now().toUtc().subtract(ago).toIso8601String()},
    where: 'id = ?',
    whereArgs: [id],
  );

  test(
    'a successful batch is marked uploaded and its photos deleted',
    () async {
      final batch = await batches.createBatch(['a', 'b']);
      await sync.syncBatch(batch.id);

      expect((await stored(batch.id)).status, UploadStatus.uploaded);
      expect(photos.deleted, ['a', 'b']);
      expect(scheduler.scheduled, 0);
    },
  );

  test('a failed batch keeps its photos and is retried', () async {
    uploads.result = UploadResult.serverError;
    final batch = await batches.createBatch(['a']);
    await sync.syncPending();

    expect((await stored(batch.id)).status, UploadStatus.failedServerError);
    expect(photos.deleted, isEmpty);
    expect(scheduler.scheduled, 1);

    uploads.result = UploadResult.success;
    await sync.syncPending();
    expect((await stored(batch.id)).status, UploadStatus.uploaded);
    expect((await stored(batch.id)).retryCount, 2);
  });

  test('batches upload in the order they were created', () async {
    await batches.createBatch(['first']);
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await batches.createBatch(['second']);
    await sync.syncPending();
    expect(uploads.uploaded, ['first', 'second']);
  });

  test('a batch created during a sync is uploaded too', () async {
    await batches.createBatch(['first']);
    Future<void>? second;
    uploads.onUpload = (_) async {
      if (second != null) return;
      final batch = await batches.createBatch(['second']);
      second = sync.syncBatch(batch.id);
    };
    await sync.syncPending();
    await second;
    expect(uploads.uploaded, ['first', 'second']);
  });

  test('an uploaded batch stays uploaded when retried offline', () async {
    final batch = await batches.createBatch(['a']);
    await sync.syncBatch(batch.id);
    connectivity.connected = false;
    await sync.syncBatch(batch.id);
    expect((await stored(batch.id)).status, UploadStatus.uploaded);
  });

  test('offline batches wait and a background retry is scheduled', () async {
    connectivity.connected = false;
    final batch = await batches.createBatch(['a']);
    await sync.syncBatch(batch.id);
    expect((await stored(batch.id)).status, UploadStatus.failedNoInternet);
    expect(scheduler.scheduled, 1);
  });

  test('an interrupted upload is picked up again', () async {
    final batch = await batches.createBatch(['a']);
    await batches.claimBatch(batch.id);
    await setLastAttempt(batch.id, const Duration(minutes: 3));
    await sync.syncPending();
    expect((await stored(batch.id)).status, UploadStatus.uploaded);
  });

  test('an upload running elsewhere is left alone but checked later', () async {
    final batch = await batches.createBatch(['a']);
    await batches.claimBatch(batch.id);
    await sync.syncPending();
    expect((await stored(batch.id)).status, UploadStatus.uploading);
    expect(uploads.uploaded, isEmpty);
    expect(scheduler.scheduled, 1);
  });

  test('clearing uploaded batches keeps waiting ones', () async {
    final done = await batches.createBatch(['a']);
    await sync.syncBatch(done.id);
    final waiting = await batches.createBatch(['b']);
    await batches.deleteUploaded();
    expect((await batches.getAll()).map((batch) => batch.id), [waiting.id]);
    final images = await (await database.database).query('batch_images');
    expect(images.single['local_path'], 'b');
  });
}
