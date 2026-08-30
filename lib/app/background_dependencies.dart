import 'package:connectivity_plus/connectivity_plus.dart';

import '../data/local/app_database.dart';
import '../data/repositories/batch_repository_impl.dart';
import '../data/repositories/connectivity_repository_impl.dart';
import '../data/services/mock_api_service.dart';
import '../data/sync/sync_coordinator.dart';
import '../data/sync/workmanager_sync_scheduler.dart';

class BackgroundDependencies {
  BackgroundDependencies._(this.database, this.syncCoordinator);
  final AppDatabase database;
  final SyncCoordinator syncCoordinator;

  static Future<BackgroundDependencies> create() async {
    final database = AppDatabase();
    final batches = BatchRepositoryImpl(database);
    final connectivity = ConnectivityRepositoryImpl(Connectivity());
    final coordinator = SyncCoordinator(
      batches,
      connectivity,
      MockApiService(),
      WorkmanagerSyncScheduler(),
    );
    return BackgroundDependencies._(database, coordinator);
  }

  Future<void> dispose() async {
    // SQLite is process-shared on Android; the operating system owns its final
    // lifetime. There are no camera or UI resources in this dependency graph.
  }
}
