import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/entities/upload_status.dart';
import '../../domain/repositories/batch_repository.dart';
import '../../domain/repositories/photo_repository.dart';

class PhotoRepositoryImpl implements PhotoRepository {
  PhotoRepositoryImpl(
    this._batches, {
    this._baseDirectory = getApplicationDocumentsDirectory,
  });

  final BatchRepository _batches;
  final Future<Directory> Function() _baseDirectory;
  final _uuid = const Uuid();

  Future<Directory> _captures() async =>
      Directory(p.join((await _baseDirectory()).path, 'captures'));

  @override
  Future<String> save(String temporaryPath) async {
    final directory = await _captures();
    await directory.create(recursive: true);
    final destination = p.join(directory.path, '${_uuid.v4()}.jpg');
    final source = File(temporaryPath);
    try {
      // A rename is atomic, so a crash cannot leave half a photo behind.
      await source.rename(destination);
    } on FileSystemException {
      await source.copy(destination);
      await delete(temporaryPath);
    }
    return destination;
  }

  @override
  Future<void> delete(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<List<String>> findUnsent() async {
    final directory = await _captures();
    if (!await directory.exists()) return const [];
    final files = await directory
        .list()
        .where((entry) => entry is File && p.extension(entry.path) == '.jpg')
        .cast<File>()
        .toList();

    // Read the queue after listing files, so a photo that is queued in between
    // is not mistaken for an unsent one.
    final uploaded = <String>{};
    final queued = <String>{};
    for (final batch in await _batches.getAll()) {
      (batch.status == UploadStatus.uploaded ? uploaded : queued).addAll(
        batch.images.map((image) => image.localPath),
      );
    }

    final unsent = <(DateTime, String)>[];
    for (final file in files) {
      if (uploaded.contains(file.path)) {
        // The app stopped after the upload but before removing the file.
        await delete(file.path);
      } else if (!queued.contains(file.path)) {
        unsent.add((await file.lastModified(), file.path));
      }
    }
    unsent.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, path) in unsent) path];
  }
}
