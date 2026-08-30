import 'dart:io';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import '../../domain/repositories/camera_repository.dart';
import '../../domain/failures/camera_failure.dart';

class CameraRepositoryImpl implements CameraRepository {
  CameraController? _controller;
  final _uuid = const Uuid();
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
    final captured = await controller.takePicture();
    final directory = Directory(
      p.join((await getApplicationDocumentsDirectory()).path, 'captures'),
    );
    await directory.create(recursive: true);
    final destination = p.join(directory.path, '${_uuid.v4()}.jpg');
    await File(captured.path).copy(destination);
    try {
      await File(captured.path).delete();
    } catch (_) {}
    return destination;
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
  Future<void> deleteStagedFile(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> dispose() async {
    await _controller?.dispose();
    _controller = null;
  }
}
