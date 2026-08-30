abstract interface class BackgroundSyncScheduler {
  Future<void> scheduleRetry();
}
