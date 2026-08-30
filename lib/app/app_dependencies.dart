import 'package:connectivity_plus/connectivity_plus.dart';

import '../data/local/app_database.dart';
import '../data/repositories/batch_repository_impl.dart';
import '../data/repositories/camera_repository_impl.dart';
import '../data/repositories/connectivity_repository_impl.dart';
import '../data/services/mock_api_service.dart';
import '../data/sync/sync_coordinator.dart';
import '../data/sync/workmanager_sync_scheduler.dart';
import '../domain/repositories/batch_repository.dart';
import '../domain/repositories/camera_repository.dart';
import '../domain/repositories/connectivity_repository.dart';

class AppDependencies {
  AppDependencies._(
    this.database,
    this.batchRepository,
    this.cameraRepository,
    this.connectivityRepository,
    this.syncCoordinator,
  );
  final AppDatabase database;
  final BatchRepository batchRepository;
  final CameraRepository cameraRepository;
  final ConnectivityRepository connectivityRepository;
  final SyncCoordinator syncCoordinator;
  static Future<AppDependencies> create() async {
    final database = AppDatabase();
    final batches = BatchRepositoryImpl(database);
    await batches.recoverInterruptedUploads(
      olderThan: const Duration(minutes: 30),
    );
    final connectivity = ConnectivityRepositoryImpl(Connectivity());
    final api = MockApiService();
    final scheduler = WorkmanagerSyncScheduler();
    return AppDependencies._(
      database,
      batches,
      CameraRepositoryImpl(),
      connectivity,
      SyncCoordinator(batches, connectivity, api, scheduler),
    );
  }

  Future<void> dispose() async {
    await cameraRepository.dispose();
  }
}
