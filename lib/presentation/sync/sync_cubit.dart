import 'dart:async';
import 'dart:developer' as developer;

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/upload_result.dart';
import '../../domain/repositories/connectivity_repository.dart';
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
  SyncCubit(this._repository, this._connectivity) : super(const SyncState()) {
    _subscriptions.addAll([
      _repository.progress.listen((progress) {
        emit(
          state.copyWith(
            progressByBatch: {
              ...state.progressByBatch,
              progress.batchId: progress,
            },
          ),
        );
      }),
      _repository.activity.listen((activity) {
        emit(
          state.copyWith(
            syncing: activity.active,
            progressByBatch: activity.active ? null : const {},
          ),
        );
      }),
    ]);
  }

  static const _connectivityDebounce = Duration(seconds: 2);

  final SyncRepository _repository;
  final ConnectivityRepository _connectivity;
  final _subscriptions = <StreamSubscription<void>>[];
  Timer? _connectivityTimer;

  /// Syncs now and again whenever the network changes.
  void start() {
    unawaited(retryNow());
    _subscriptions.add(
      _connectivity.changes.listen((_) {
        _connectivityTimer?.cancel();
        _connectivityTimer = Timer(_connectivityDebounce, retryNow);
      }),
    );
  }

  /// Safe to call during a sync: the repository runs requests one at a time.
  Future<void> retryNow({String? batchId}) async {
    emit(state.copyWith(clearError: true));
    try {
      if (batchId == null) {
        await _repository.syncPending();
      } else {
        await _repository.syncBatch(batchId);
      }
    } catch (error, stackTrace) {
      developer.log(
        'Sync failed',
        name: 'CameraSync.Sync',
        error: error,
        stackTrace: stackTrace,
      );
      if (isClosed) return;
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
    _connectivityTimer?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}
