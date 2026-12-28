import 'dart:developer' as developer;
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../data/sync/workmanager_sync_scheduler.dart';
import 'app_dependencies.dart';

/// Entry point for Workmanager, which runs it in a separate isolate.
@pragma('vm:entry-point')
void backgroundSyncDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    try {
      final retry = WorkerRetryRequest();
      await BackgroundDependencies(retry).syncRepository.syncPending();
      return !retry.retryNeeded;
    } catch (error, stackTrace) {
      developer.log(
        'Background sync failed',
        name: 'CameraSync.Background',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  });
}
