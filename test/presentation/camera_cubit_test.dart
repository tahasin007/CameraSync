import 'dart:async';

import 'package:camera_sync/presentation/camera/camera_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeCamera camera;
  late FakePhotos photos;
  late CameraCubit cubit;
  setUp(() {
    camera = FakeCamera();
    photos = FakePhotos();
    cubit = CameraCubit(camera, photos);
  });

  test('camera restarts after several pause events', () async {
    await cubit.initialize();
    await cubit.appPaused();
    await cubit.appPaused();
    expect(cubit.state.phase, CameraPhase.loading);
    await cubit.appResumed();
    expect(cubit.state.phase, CameraPhase.ready);
    expect(camera.opened, 2);
  });

  test('leaving while the camera starts does not keep it open', () async {
    camera.opening = Completer();
    final starting = cubit.initialize();
    await cubit.appPaused();
    camera.opening!.complete();
    await starting;
    expect(cubit.state.phase, CameraPhase.loading);
    await cubit.appResumed();
    expect(cubit.state.phase, CameraPhase.ready);
  });

  test('returning while the camera closes restarts it', () async {
    camera.opening = Completer();
    camera.closing = Completer();
    final starting = cubit.initialize();
    await cubit.appPaused();
    camera.opening!.complete();
    await pumpEventQueue();
    await cubit.appResumed();
    camera.closing!.complete();
    await starting;
    expect(cubit.state.phase, CameraPhase.ready);
    expect(camera.opened, 2);
  });

  test('unsent photos are restored before new ones', () async {
    photos.unsent = ['old'];
    await cubit.initialize();
    await cubit.capture();
    await cubit.restoreUnsentPhotos();
    expect(cubit.state.stagedPaths, ['old', 'saved/1.jpg']);
  });

  test('queueing photos keeps ones captured in the meantime', () async {
    await cubit.initialize();
    await cubit.capture();
    final queued = cubit.state.stagedPaths;
    await cubit.capture();
    cubit.unstage(queued);
    expect(cubit.state.stagedPaths, ['saved/2.jpg']);
    expect(photos.deleted, isEmpty);
  });

  test('removing a photo deletes its file', () async {
    await cubit.initialize();
    await cubit.capture();
    await cubit.removeStaged('saved/1.jpg');
    expect(cubit.state.stagedPaths, isEmpty);
    expect(photos.deleted, ['saved/1.jpg']);
  });
}
