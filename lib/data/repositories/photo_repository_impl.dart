import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/repositories/photo_repository.dart';

class PhotoRepositoryImpl implements PhotoRepository {
  PhotoRepositoryImpl({this._baseDirectory = getApplicationDocumentsDirectory});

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
}
