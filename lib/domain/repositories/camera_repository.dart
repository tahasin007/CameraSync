import 'dart:ui';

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
  Future<String> capture();
  Future<void> setZoom(double zoom);
  Future<void> setFocusPoint(Offset point);
  Future<void> deleteStagedFile(String path);
  Future<void> dispose();
}
