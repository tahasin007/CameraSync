import 'dart:async';

import 'package:camera/camera.dart';
import 'package:camera_sync/data/local/app_database.dart';
import 'package:camera_sync/domain/entities/batch_image.dart';
import 'package:camera_sync/domain/entities/upload_result.dart';
import 'package:camera_sync/domain/repositories/camera_repository.dart';
import 'package:camera_sync/domain/repositories/connectivity_repository.dart';
import 'package:camera_sync/domain/repositories/photo_repository.dart';
import 'package:camera_sync/domain/services/background_sync_scheduler.dart';
import 'package:camera_sync/domain/services/upload_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Gives each test its own empty in-memory database.
AppDatabase createTestDatabase() {
  sqfliteFfiInit();
  return AppDatabase(
    open: (options) => databaseFactoryFfiNoIsolate.openDatabase(
      inMemoryDatabasePath,
      options: options,
    ),
  );
}

class FakeConnectivity implements ConnectivityRepository {
  bool connected = true;
  final controller = StreamController<bool>.broadcast();
  @override
  Stream<bool> get changes => controller.stream;
  @override
  Future<bool> get isConnected async => connected;
}

class FakeUploads implements UploadService {
  UploadResult result = UploadResult.success;

  /// Runs before each upload finishes.
  Future<void> Function(BatchImage image)? onUpload;
  final uploaded = <String>[];

  @override
  Future<UploadResult> uploadImage(BatchImage image) async {
    await onUpload?.call(image);
    if (result == UploadResult.success) uploaded.add(image.localPath);
    return result;
  }
}

class FakeScheduler implements BackgroundSyncScheduler {
  int scheduled = 0;
  @override
  Future<void> scheduleRetry() async => scheduled++;
}

class FakePhotos implements PhotoRepository {
  List<String> unsent = [];
  final deleted = <String>[];
  @override
  Future<String> save(String temporaryPath) async => 'saved/$temporaryPath';
  @override
  Future<void> delete(String path) async => deleted.add(path);
  @override
  Future<List<String>> findUnsent() async => unsent;
}

class FakeCamera implements CameraRepository {
  int opened = 0;
  int captures = 0;
  Completer<void>? opening;
  Completer<void>? closing;
  @override
  Future<CameraSession> initialize() async {
    opened++;
    await opening?.future;
    return CameraSession(
      controller: CameraController(
        const CameraDescription(
          name: 'back',
          lensDirection: CameraLensDirection.back,
          sensorOrientation: 90,
        ),
        ResolutionPreset.low,
      ),
      minZoom: 1,
      maxZoom: 4,
    );
  }

  @override
  Future<String> capture() async => '${++captures}.jpg';
  @override
  Future<void> setZoom(double zoom) async {}
  @override
  Future<void> setFocusPoint(FocusPoint point) async {}
  @override
  Future<void> dispose() async => closing?.future;
}
