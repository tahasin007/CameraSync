import 'package:camera_sync/data/local/queue_change_bus.dart';
import 'package:camera_sync/data/repositories/batch_repository_impl.dart';
import 'package:camera_sync/presentation/pending/pending_uploads_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';

void main() {
  test('tapping upload twice creates one batch', () async {
    final batches = BatchRepositoryImpl(createTestDatabase(), QueueChangeBus());
    final cubit = PendingUploadsCubit(batches);
    final results = await Future.wait([
      cubit.createBatch(['a']),
      cubit.createBatch(['a']),
    ]);
    expect(results.nonNulls, hasLength(1));
    expect(await batches.getAll(), hasLength(1));
    expect(cubit.state.saving, isFalse);
  });

  test('a failed save reports the error each time', () async {
    final batches = BatchRepositoryImpl(createTestDatabase(), QueueChangeBus());
    final cubit = PendingUploadsCubit(batches);
    final errors = <String?>[];
    cubit.stream.listen((state) => errors.add(state.error));
    await cubit.createBatch([]);
    await cubit.createBatch([]);
    await Future<void>.delayed(Duration.zero);
    expect(errors.where((error) => error == null), isNotEmpty);
    expect(cubit.state.error, contains('still staged'));
  });
}
