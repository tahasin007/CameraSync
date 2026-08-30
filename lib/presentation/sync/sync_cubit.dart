import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/upload_result.dart';
import '../../domain/repositories/sync_repository.dart';

class SyncState extends Equatable {
  const SyncState({
    this.syncing = false,
    this.progressByBatch = const {},
    this.error,
  });
  final bool syncing;
  final Map<String, SyncProgress> progressByBatch;
  final String? error;

  SyncState copyWith({
    bool? syncing,
    Map<String, SyncProgress>? progressByBatch,
    String? error,
    bool clearError = false,
  }) => SyncState(
    syncing: syncing ?? this.syncing,
    progressByBatch: progressByBatch ?? this.progressByBatch,
    error: clearError ? null : error ?? this.error,
  );

  @override
  List<Object?> get props => [syncing, progressByBatch, error];
}

class SyncCubit extends Cubit<SyncState> {
  SyncCubit(this._repository) : super(const SyncState()) {
    _progressSubscription = _repository.progress.listen((progress) {
      emit(
        state.copyWith(
          progressByBatch: {
            ...state.progressByBatch,
            progress.batchId: progress,
          },
        ),
      );
    });
    _activitySubscription = _repository.activity.listen((activity) {
      emit(state.copyWith(syncing: activity.active));
    });
  }
  final SyncRepository _repository;
  late final StreamSubscription<SyncProgress> _progressSubscription;
  late final StreamSubscription<SyncActivity> _activitySubscription;

  void start() => unawaited(retryNow());

  Future<void> retryNow({String? batchId}) async {
    if (state.syncing) return;
    emit(state.copyWith(clearError: true));
    try {
      if (batchId == null) {
        await _repository.syncPending();
      } else {
        await _repository.syncBatch(batchId);
      }
    } catch (_) {
      emit(
        state.copyWith(
          error: 'Upload could not be completed. It remains safely queued.',
        ),
      );
    }
  }

  void clearError() => emit(state.copyWith(clearError: true));

  @override
  Future<void> close() async {
    await _progressSubscription.cancel();
    await _activitySubscription.cancel();
    return super.close();
  }
}
