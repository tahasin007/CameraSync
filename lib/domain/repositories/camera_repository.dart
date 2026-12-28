class FocusPoint {
  const FocusPoint(this.x, this.y);
  final double x;
  final double y;
}

class CameraSession {
  const CameraSession({
    required this.controller,
    required this.minZoom,
    required this.maxZoom,
  });
  final Object controller;
  final double minZoom;
  final double maxZoom;
}

abstract interface class CameraRepository {
  Future<CameraSession> initialize();

  /// Takes a photo and returns the path of a temporary file.
  Future<String> capture();
  Future<void> setZoom(double zoom);
  Future<void> setFocusPoint(FocusPoint point);
  Future<void> dispose();
}
