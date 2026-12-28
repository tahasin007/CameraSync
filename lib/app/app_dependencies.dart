import 'package:connectivity_plus/connectivity_plus.dart';

import '../data/local/app_database.dart';
import '../data/local/queue_change_bus.dart';
import '../data/repositories/batch_repository_impl.dart';
import '../data/repositories/camera_repository_impl.dart';
import '../data/repositories/connectivity_repository_impl.dart';
import '../data/repositories/photo_repository_impl.dart';
import '../data/services/mock_api_service.dart';
import '../data/sync/sync_coordinator.dart';
import '../domain/repositories/batch_repository.dart';
import '../domain/repositories/camera_repository.dart';
import '../domain/repositories/connectivity_repository.dart';
import '../domain/repositories/photo_repository.dart';
import '../domain/repositories/sync_repository.dart';
import '../domain/services/background_sync_scheduler.dart';

/// What the running app needs.
class AppDependencies {
  AppDependencies(BackgroundSyncScheduler scheduler)
    : _core = _SyncDependencies(scheduler) {
    _core.bus.receiveFromBackground();
  }

  final _SyncDependencies _core;
  final CameraRepository cameraRepository = CameraRepositoryImpl();
  BatchRepository get batchRepository => _core.batches;
  PhotoRepository get photoRepository => _core.photos;
  ConnectivityRepository get connectivityRepository => _core.connectivity;
  SyncRepository get syncRepository => _core.sync;
}

/// What the background worker needs. It has no camera or UI.
class BackgroundDependencies {
  BackgroundDependencies(BackgroundSyncScheduler scheduler)
    : syncRepository = _SyncDependencies(scheduler).sync;

  final SyncRepository syncRepository;
}

class _SyncDependencies {
  _SyncDependencies(BackgroundSyncScheduler scheduler) {
    batches = BatchRepositoryImpl(AppDatabase(), bus);
    photos = PhotoRepositoryImpl(batches);
    sync = SyncCoordinator(
      batches,
      photos,
      connectivity,
      MockApiService(),
      scheduler,
    );
  }

  final bus = QueueChangeBus();
  final ConnectivityRepository connectivity = ConnectivityRepositoryImpl(
    Connectivity(),
  );
  late final BatchRepository batches;
  late final PhotoRepository photos;
  late final SyncRepository sync;
}
