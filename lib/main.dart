import 'dart:async';
import 'dart:developer' as developer;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:workmanager/workmanager.dart';

import 'app/app_dependencies.dart';
import 'app/background_dependencies.dart';
import 'presentation/camera/camera_cubit.dart';
import 'presentation/camera/camera_preview_screen.dart';
import 'presentation/pending/pending_uploads_cubit.dart';
import 'presentation/sync/sync_cubit.dart';

const syncTaskName = 'cameraSyncPendingUploads';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    ui.DartPluginRegistrant.ensureInitialized();
    BackgroundDependencies? dependencies;
    try {
      dependencies = await BackgroundDependencies.create();
      await dependencies.syncCoordinator.syncPending();
      return true;
    } catch (_) {
      return false;
    } finally {
      await dependencies?.dispose();
    }
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = await AppDependencies.create();
  await Workmanager().initialize(callbackDispatcher);
  await Workmanager().registerPeriodicTask(
    'camera-sync-periodic',
    syncTaskName,
    frequency: const Duration(minutes: 15),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
  runApp(CameraSyncApp(dependencies: dependencies));
}

class CameraSyncApp extends StatefulWidget {
  const CameraSyncApp({super.key, required this.dependencies});
  final AppDependencies dependencies;
  @override
  State<CameraSyncApp> createState() => _CameraSyncAppState();
}

class _CameraSyncAppState extends State<CameraSyncApp> {
  StreamSubscription<dynamic>? _connectivitySubscription;
  Timer? _connectivityDebounce;
  @override
  void initState() {
    super.initState();
    _connectivitySubscription = widget
        .dependencies
        .connectivityRepository
        .changes
        .listen((_) {
          _connectivityDebounce?.cancel();
          _connectivityDebounce = Timer(
            const Duration(seconds: 2),
            _syncSafely,
          );
        });
  }

  void _syncSafely() {
    unawaited(
      widget.dependencies.syncCoordinator.syncPending().catchError((
        Object error,
        StackTrace stackTrace,
      ) {
        developer.log(
          'Automatic sync failed',
          name: 'CameraSync.Sync',
          error: error,
          stackTrace: stackTrace,
        );
      }),
    );
  }

  @override
  void dispose() {
    _connectivityDebounce?.cancel();
    _connectivitySubscription?.cancel();
    widget.dependencies.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(
        create: (_) =>
            CameraCubit(widget.dependencies.cameraRepository)..initialize(),
      ),
      BlocProvider(
        create: (_) =>
            PendingUploadsCubit(widget.dependencies.batchRepository)
              ..observeBatches(),
      ),
      BlocProvider(
        lazy: false,
        create: (_) => SyncCubit(widget.dependencies.syncCoordinator)..start(),
      ),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'CameraSync',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xff2357d9),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const CameraPreviewScreen(),
    ),
  );
}
