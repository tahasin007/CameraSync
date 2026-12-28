import 'dart:io';

import 'package:camera_sync/data/repositories/photo_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('camera_sync'));
  tearDown(() => directory.deleteSync(recursive: true));

  test('saving a photo moves the camera file', () async {
    final photos = PhotoRepositoryImpl(baseDirectory: () async => directory);
    final file = File(p.join(directory.path, 'photo'))..writeAsStringSync('x');
    final saved = await photos.save(file.path);
    expect(file.existsSync(), isFalse);
    expect(File(saved).readAsStringSync(), 'x');
  });
}
