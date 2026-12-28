import 'dart:io';

import 'package:camera_sync/data/local/queue_change_bus.dart';
import 'package:camera_sync/data/repositories/batch_repository_impl.dart';
import 'package:camera_sync/data/repositories/photo_repository_impl.dart';
import 'package:camera_sync/domain/entities/upload_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../fakes.dart';

void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('camera_sync'));
  tearDown(() => directory.deleteSync(recursive: true));

  test('only photos outside the queue are unsent', () async {
    final batches = BatchRepositoryImpl(createTestDatabase(), QueueChangeBus());
    final photos = PhotoRepositoryImpl(
      batches,
      baseDirectory: () async => directory,
    );
    Future<String> capture(String name) async {
      final file = File(p.join(directory.path, name))..writeAsStringSync(name);
      final saved = await photos.save(file.path);
      expect(file.existsSync(), isFalse);
      return saved;
    }

    expect(await photos.findUnsent(), isEmpty);
    final staged = await capture('staged');
    final waiting = await capture('waiting');
    final uploaded = await capture('uploaded');
    await batches.createBatch([waiting]);
    final done = await batches.createBatch([uploaded]);
    await batches.updateStatus(done.id, UploadStatus.uploaded);

    expect(await photos.findUnsent(), [staged]);
    expect(File(waiting).existsSync(), isTrue);
    expect(File(uploaded).existsSync(), isFalse, reason: 'leftover removed');
  });
}
