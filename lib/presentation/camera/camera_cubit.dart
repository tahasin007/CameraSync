import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/repositories/camera_repository_impl.dart';
import '../../domain/repositories/camera_repository.dart';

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
  CameraCubit(this._repository) : super(const CameraState());
  final CameraRepository _repository;
  double _zoomAtGestureStart = 1;
  Future<void> initialize() async {
    emit(state.copyWith(phase: CameraPhase.loading, clearMessage: true));
    try {
      final session = await _repository.initialize();
      final initialZoom = 1.0
          .clamp(session.minZoom, session.maxZoom)
          .toDouble();
      await _repository.setZoom(initialZoom);
      emit(
        state.copyWith(
          phase: CameraPhase.ready,
          controller: session.controller as CameraController,
          minZoom: session.minZoom,
          maxZoom: session.maxZoom,
          zoom: initialZoom,
        ),
      );
    } on CameraPermissionDenied catch (error) {
      emit(
        state.copyWith(
          phase: error.permanently
              ? CameraPhase.permissionPermanentlyDenied
              : CameraPhase.permissionDenied,
        ),
      );
    } on CameraUnavailable {
      emit(state.copyWith(phase: CameraPhase.unavailable));
    } catch (_) {
      emit(
        state.copyWith(
          phase: CameraPhase.error,
          message: 'Could not initialize the camera.',
        ),
      );
    }
  }

  Future<void> capture() async {
    if (state.phase != CameraPhase.ready || state.isCapturing) return;
    emit(state.copyWith(isCapturing: true, clearMessage: true));
    try {
      final path = await _repository.capture();
      emit(
        state.copyWith(
          stagedPaths: [...state.stagedPaths, path],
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
    try {
      await _repository.deleteStagedFile(path);
    } catch (_) {}
    emit(state.copyWith(stagedPaths: [...state.stagedPaths]..remove(path)));
  }

  void clearStaged() => emit(state.copyWith(stagedPaths: const []));
  void beginScale() => _zoomAtGestureStart = state.zoom;
  Future<void> updateScale(double scale) =>
      setZoom(_zoomAtGestureStart * scale);
  Future<void> setZoom(double value) async {
    final zoom = value.clamp(state.minZoom, state.maxZoom).toDouble();
    try {
      await _repository.setZoom(zoom);
      emit(state.copyWith(zoom: zoom));
    } catch (_) {
      emit(state.copyWith(message: 'Zoom is not supported at that level.'));
    }
  }

  Future<void> focus(Offset normalized) async {
    try {
      await _repository.setFocusPoint(normalized);
    } catch (_) {
      emit(
        state.copyWith(
          message: 'Manual focus is not supported on this camera.',
        ),
      );
    }
  }

  void clearMessage() => emit(state.copyWith(clearMessage: true));

  @override
  Future<void> close() async {
    for (final path in state.stagedPaths) {
      await _repository.deleteStagedFile(path);
    }
    await _repository.dispose();
    return super.close();
  }
}
