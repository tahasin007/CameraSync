import 'package:workmanager/workmanager.dart';

import '../../domain/services/background_sync_scheduler.dart';

/// Schedules background work from the running app.
class WorkmanagerSyncScheduler implements BackgroundSyncScheduler {
  static const _taskName = 'cameraSyncPendingUploads';
  static final _whenConnected = Constraints(networkType: NetworkType.connected);

  Future<void> initialize(Function callbackDispatcher) async {
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().registerPeriodicTask(
      'camera-sync-periodic',
      _taskName,
      frequency: const Duration(minutes: 15),
      constraints: _whenConnected,
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  @override
  Future<void> scheduleRetry() => Workmanager().registerOneOffTask(
    'camera-sync-retry',
    _taskName,
    initialDelay: const Duration(minutes: 1),
    constraints: _whenConnected,
    existingWorkPolicy: ExistingWorkPolicy.keep,
  );
}

/// Used inside the background worker, which must not schedule itself: replacing
/// its own task would cancel it mid-upload. It reports [retryNeeded] instead,
/// and Workmanager retries with increasing delays.
class WorkerRetryRequest implements BackgroundSyncScheduler {
  bool retryNeeded = false;

  @override
  Future<void> scheduleRetry() async => retryNeeded = true;
}
