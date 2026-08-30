import 'package:workmanager/workmanager.dart';

import '../../domain/services/background_sync_scheduler.dart';

class WorkmanagerSyncScheduler implements BackgroundSyncScheduler {
  static const taskName = 'cameraSyncPendingUploads';

  @override
  Future<void> scheduleRetry() => Workmanager().registerOneOffTask(
    'camera-sync-retry',
    taskName,
    initialDelay: const Duration(minutes: 1),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingWorkPolicy.replace,
  );
}
