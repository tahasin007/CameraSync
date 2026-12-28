import 'dart:async';
import 'dart:developer' as developer;

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/batch.dart';
import '../../domain/entities/upload_status.dart';
import '../../domain/repositories/batch_repository.dart';

class PendingUploadsState extends Equatable {
  const PendingUploadsState({
    this.batches = const [],
    this.loading = true,
    this.saving = false,
    this.error,
  });
  final List<Batch> batches;
  final bool loading;

  /// A new batch is being written to the queue.
  final bool saving;
  final String? error;

  int get waitingCount => batches.length - uploadedCount;
  int get uploadedCount =>
      batches.where((batch) => batch.status == UploadStatus.uploaded).length;

  PendingUploadsState copyWith({
    List<Batch>? batches,
    bool? loading,
    bool? saving,
    String? error,
    bool clearError = false,
  }) => PendingUploadsState(
    batches: batches ?? this.batches,
    loading: loading ?? this.loading,
    saving: saving ?? this.saving,
    error: clearError ? null : error ?? this.error,
  );

  @override
  List<Object?> get props => [batches, loading, saving, error];
}

class PendingUploadsCubit extends Cubit<PendingUploadsState> {
  PendingUploadsCubit(this._repository) : super(const PendingUploadsState());
  final BatchRepository _repository;
  StreamSubscription<List<Batch>>? _subscription;

  void observeBatches() {
    _subscription = _repository.watchAll().listen(
      _showBatches,
      onError: (_) => _showError('Could not read the local upload queue.'),
    );
  }

  Future<void> refresh() => _run(
    () async => _showBatches(await _repository.getAll()),
    errorMessage: 'Could not refresh the local upload queue.',
  );

  Future<void> clearUploaded() => _run(
    _repository.deleteUploaded,
    errorMessage: 'Could not clear the uploaded items.',
  );

  /// Returns null if the batch was not saved.
  Future<Batch?> createBatch(List<String> paths) async {
    if (state.saving) return null;
    emit(state.copyWith(saving: true, clearError: true));
    final batch = await _run(
      () => _repository.createBatch(paths),
      errorMessage: 'Could not save this batch. Your photos are still staged.',
    );
    emit(state.copyWith(saving: false));
    return batch;
  }

  Future<T?> _run<T>(
    Future<T> Function() action, {
    required String errorMessage,
  }) async {
    try {
      return await action();
    } catch (error, stackTrace) {
      developer.log(
        errorMessage,
        name: 'CameraSync.PendingUploads',
        error: error,
        stackTrace: stackTrace,
      );
      _showError(errorMessage);
      return null;
    }
  }

  void _showBatches(List<Batch> batches) =>
      emit(state.copyWith(batches: batches, loading: false, clearError: true));

  void _showError(String message) =>
      emit(state.copyWith(loading: false, error: message));

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
