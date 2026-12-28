import 'dart:async';
import 'dart:developer' as developer;

import 'package:camera/camera.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/failures/camera_failure.dart';
import '../../domain/repositories/camera_repository.dart';
import '../../domain/repositories/photo_repository.dart';

enum CameraPhase {
  loading,
  ready,
  permissionDenied,
  permissionPermanentlyDenied,
  unavailable,
  error,
}

class CameraState extends Equatable {
  const CameraState({
    this.phase = CameraPhase.loading,
    this.controller,
    this.minZoom = 1,
    this.maxZoom = 1,
    this.zoom = 1,
    this.stagedPaths = const [],
    this.isCapturing = false,
    this.message,
  });
  final CameraPhase phase;
  final CameraController? controller;
  final double minZoom, maxZoom, zoom;
  final List<String> stagedPaths;
  final bool isCapturing;
  final String? message;
  CameraState copyWith({
    CameraPhase? phase,
    CameraController? controller,
    double? minZoom,
    double? maxZoom,
    double? zoom,
    List<String>? stagedPaths,
    bool? isCapturing,
    String? message,
    bool clearMessage = false,
  }) => CameraState(
    phase: phase ?? this.phase,
    controller: controller ?? this.controller,
    minZoom: minZoom ?? this.minZoom,
    maxZoom: maxZoom ?? this.maxZoom,
    zoom: zoom ?? this.zoom,
    stagedPaths: stagedPaths ?? this.stagedPaths,
    isCapturing: isCapturing ?? this.isCapturing,
    message: clearMessage ? null : message ?? this.message,
  );
  @override
  List<Object?> get props => [
    phase,
    controller,
    minZoom,
    maxZoom,
    zoom,
    stagedPaths,
    isCapturing,
    message,
  ];
}

class CameraCubit extends Cubit<CameraState> {
  CameraCubit(this._camera, this._photos) : super(const CameraState());
  final CameraRepository _camera;
  final PhotoRepository _photos;
  double _zoomAtGestureStart = 1;
  bool _initializing = false;
  bool _inBackground = false;
  bool _resumeCamera = false;
  bool _zoomInFlight = false;
  double? _pendingZoom;

  void start() {
    unawaited(initialize());
    unawaited(restoreUnsentPhotos());
  }

  Future<void> initialize() async {
    if (_initializing) return;
    _initializing = true;
    emit(state.copyWith(phase: CameraPhase.loading, clearMessage: true));
    try {
      final session = await _camera.initialize();
      final initialZoom = 1.0
          .clamp(session.minZoom, session.maxZoom)
          .toDouble();
      await _camera.setZoom(initialZoom);
      if (_inBackground) {
        // The app was left while the camera was starting.
        _resumeCamera = true;
        await _camera.dispose();
      } else {
        _resumeCamera = false;
        emit(
          state.copyWith(
            phase: CameraPhase.ready,
            controller: session.controller as CameraController,
            minZoom: session.minZoom,
            maxZoom: session.maxZoom,
            zoom: initialZoom,
          ),
        );
      }
    } on CameraPermissionFailure catch (error) {
      emit(
        state.copyWith(
          phase: error.permanentlyDenied
              ? CameraPhase.permissionPermanentlyDenied
              : CameraPhase.permissionDenied,
        ),
      );
    } on CameraUnavailableFailure {
      emit(state.copyWith(phase: CameraPhase.unavailable));
    } catch (_) {
      emit(
        state.copyWith(
          phase: CameraPhase.error,
          message: 'Could not initialize the camera.',
        ),
      );
    } finally {
      _initializing = false;
    }
    // The user may have come back before the camera finished closing.
    if (_resumeCamera && !_inBackground) await appResumed();
  }

  /// Brings back photos that were staged when the app was last closed.
  Future<void> restoreUnsentPhotos() async {
    try {
      final unsent = await _photos.findUnsent();
      final restored = unsent.where(
        (path) => !state.stagedPaths.contains(path),
      );
      emit(state.copyWith(stagedPaths: [...restored, ...state.stagedPaths]));
    } catch (error, stackTrace) {
      developer.log(
        'Could not restore unsent photos',
        name: 'CameraSync.Camera',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> capture() async {
    if (state.phase != CameraPhase.ready || state.isCapturing) return;
    emit(state.copyWith(isCapturing: true, clearMessage: true));
    try {
      final path = await _photos.save(await _camera.capture());
      emit(
        state.copyWith(
          stagedPaths: [
            ...state.stagedPaths.where((staged) => staged != path),
            path,
          ],
          isCapturing: false,
        ),
      );
    } catch (_) {
      emit(
        state.copyWith(
          isCapturing: false,
          message: 'Photo capture failed. Please try again.',
        ),
      );
    }
  }

  Future<void> removeStaged(String path) async {
    unstage([path]);
    try {
      await _photos.delete(path);
    } catch (error, stackTrace) {
      developer.log(
        'Could not delete a removed photo',
        name: 'CameraSync.Camera',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Takes photos out of the tray without deleting their files.
  void unstage(List<String> paths) => emit(
    state.copyWith(
      stagedPaths: [
        for (final path in state.stagedPaths)
          if (!paths.contains(path)) path,
      ],
    ),
  );

  void beginScale() => _zoomAtGestureStart = state.zoom;
  Future<void> updateScale(double scale) =>
      setZoom(_zoomAtGestureStart * scale);
  Future<void> setZoom(double value) async {
    _pendingZoom = value.clamp(state.minZoom, state.maxZoom).toDouble();
    if (_zoomInFlight) return;
    _zoomInFlight = true;
    try {
      while (_pendingZoom != null) {
        final zoom = _pendingZoom!;
        _pendingZoom = null;
        await _camera.setZoom(zoom);
        emit(state.copyWith(zoom: zoom));
      }
    } catch (_) {
      _pendingZoom = null;
      if (state.phase == CameraPhase.ready) {
        emit(state.copyWith(message: 'Zoom is not supported at that level.'));
      }
    } finally {
      _zoomInFlight = false;
    }
  }

  Future<void> focus(FocusPoint normalized) async {
    try {
      await _camera.setFocusPoint(normalized);
    } catch (_) {
      emit(
        state.copyWith(
          message: 'Manual focus is not supported on this camera.',
        ),
      );
    }
  }

  void clearMessage() => emit(state.copyWith(clearMessage: true));

  /// Android can report several steps while the app is leaving the screen, so
  /// this may run more than once before [appResumed].
  Future<void> appPaused() async {
    _inBackground = true;
    _pendingZoom = null;
    if (state.phase == CameraPhase.permissionPermanentlyDenied) {
      _resumeCamera = true;
    } else if (state.phase == CameraPhase.ready) {
      _resumeCamera = true;
      // Remove the preview first: it cannot be drawn once the camera is closed.
      emit(state.copyWith(phase: CameraPhase.loading));
      await _camera.dispose();
    }
  }

  Future<void> appResumed() async {
    _inBackground = false;
    if (!_resumeCamera || _initializing) return;
    _resumeCamera = false;
    await initialize();
  }

  @override
  Future<void> close() async {
    await _camera.dispose();
    return super.close();
  }
}
