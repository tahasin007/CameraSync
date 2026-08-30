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
    this.error,
  });
  final List<Batch> batches;
  final bool loading;
  final String? error;
  int get activeCount =>
      batches.where((batch) => batch.status != UploadStatus.uploaded).length;
  @override
  List<Object?> get props => [batches, loading, error];
}

class PendingUploadsCubit extends Cubit<PendingUploadsState> {
  PendingUploadsCubit(this._repository) : super(const PendingUploadsState());
  final BatchRepository _repository;
  StreamSubscription<List<Batch>>? _subscription;
  void observeBatches() {
    _subscription = _repository.watchAll().listen(
      (batches) => emit(PendingUploadsState(batches: batches, loading: false)),
      onError: (_) => emit(
        const PendingUploadsState(
          loading: false,
          error: 'Could not read the local upload queue.',
        ),
      ),
    );
  }

  Future<void> refresh() async {
    try {
      emit(
        PendingUploadsState(
          batches: await _repository.getAll(),
          loading: false,
        ),
      );
    } catch (error, stackTrace) {
      developer.log(
        'Could not refresh the local upload queue',
        name: 'CameraSync.PendingUploads',
        error: error,
        stackTrace: stackTrace,
      );
      emit(
        PendingUploadsState(
          batches: state.batches,
          loading: false,
          error: 'Could not refresh the local upload queue.',
        ),
      );
    }
  }

  Future<Batch?> createBatch(List<String> paths) async {
    try {
      return await _repository.createBatch(paths);
    } catch (error, stackTrace) {
      developer.log(
        'Could not save a captured batch',
        name: 'CameraSync.PendingUploads',
        error: error,
        stackTrace: stackTrace,
      );
      emit(
        PendingUploadsState(
          batches: state.batches,
          loading: false,
          error: 'Could not save this batch. Your photos are still staged.',
        ),
      );
      return null;
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
