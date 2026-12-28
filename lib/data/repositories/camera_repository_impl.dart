import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../domain/failures/camera_failure.dart';
import '../../domain/repositories/camera_repository.dart';

class CameraRepositoryImpl implements CameraRepository {
  CameraController? _controller;

  @override
  Future<CameraSession> initialize() async {
    await dispose();
    final permission = await Permission.camera.request();
    if (!permission.isGranted) {
      throw CameraPermissionFailure(
        permanentlyDenied: permission.isPermanentlyDenied,
      );
    }
    final cameras = await availableCameras();
    if (cameras.isEmpty) throw const CameraUnavailableFailure();
    final back = cameras.where(
      (camera) => camera.lensDirection == CameraLensDirection.back,
    );
    final controller = CameraController(
      back.isEmpty ? cameras.first : back.first,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    try {
      await controller.initialize();
      _controller = controller;
      return CameraSession(
        controller: controller,
        minZoom: await controller.getMinZoomLevel(),
        maxZoom: await controller.getMaxZoomLevel(),
      );
    } catch (_) {
      await controller.dispose();
      if (identical(_controller, controller)) _controller = null;
      rethrow;
    }
  }

  @override
  Future<String> capture() async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        controller.value.isTakingPicture) {
      throw StateError('Camera is not ready.');
    }
    return (await controller.takePicture()).path;
  }

  @override
  Future<void> setZoom(double zoom) async => _controller?.setZoomLevel(zoom);

  @override
  Future<void> setFocusPoint(FocusPoint point) async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.setFocusPoint(Offset(point.x, point.y));
    } on CameraException {
      /* Unsupported on some devices. */
    }
  }

  @override
  Future<void> dispose() async {
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }
}
