/// Photo files on this device, before and after they join an upload batch.
abstract interface class PhotoRepository {
  /// Moves a camera file into app storage and returns its new path.
  Future<String> save(String temporaryPath);

  Future<void> delete(String path);

  /// Photos that were captured but never added to a batch, oldest first.
  Future<List<String>> findUnsent();
}
