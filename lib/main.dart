import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'app/app_dependencies.dart';
import 'app/background_sync.dart';
import 'data/sync/workmanager_sync_scheduler.dart';
import 'presentation/camera/camera_cubit.dart';
import 'presentation/camera/camera_preview_screen.dart';
import 'presentation/pending/pending_uploads_cubit.dart';
import 'presentation/sync/sync_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final scheduler = WorkmanagerSyncScheduler();
  try {
    await scheduler.initialize(backgroundSyncDispatcher);
  } catch (error, stackTrace) {
    // The camera and foreground uploads still work without background sync.
    developer.log(
      'Background sync is unavailable',
      name: 'CameraSync.Background',
      error: error,
      stackTrace: stackTrace,
    );
  }
  runApp(CameraSyncApp(dependencies: AppDependencies(scheduler)));
}

class CameraSyncApp extends StatelessWidget {
  const CameraSyncApp({super.key, required this.dependencies});
  final AppDependencies dependencies;

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(
        create: (_) => CameraCubit(
          dependencies.cameraRepository,
          dependencies.photoRepository,
        )..initialize(),
      ),
      BlocProvider(
        create: (_) =>
            PendingUploadsCubit(dependencies.batchRepository)..observeBatches(),
      ),
      BlocProvider(
        lazy: false,
        create: (_) => SyncCubit(
          dependencies.syncRepository,
          dependencies.connectivityRepository,
        )..start(),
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
