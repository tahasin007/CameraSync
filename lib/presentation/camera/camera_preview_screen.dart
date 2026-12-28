import 'dart:io';
import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../domain/repositories/camera_repository.dart';
import '../pending/pending_uploads_cubit.dart';
import '../pending/pending_uploads_screen.dart';
import '../sync/sync_cubit.dart';
import 'camera_cubit.dart';

class CameraPreviewScreen extends StatefulWidget {
  const CameraPreviewScreen({super.key});
  @override
  State<CameraPreviewScreen> createState() => _CameraPreviewScreenState();
}

class _CameraPreviewScreenState extends State<CameraPreviewScreen>
    with WidgetsBindingObserver {
  Offset? _focusPoint;
  int _focusToken = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      unawaited(context.read<CameraCubit>().appPaused());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(context.read<CameraCubit>().appResumed());
      unawaited(context.read<PendingUploadsCubit>().refresh());
    }
  }

  void _showFocus(Offset local, Size size, CameraController controller) {
    final token = ++_focusToken;
    setState(() => _focusPoint = local);
    final preview = controller.value.previewSize!;
    final sourceWidth = preview.height;
    final sourceHeight = preview.width;
    final scale = (size.width / sourceWidth) > (size.height / sourceHeight)
        ? size.width / sourceWidth
        : size.height / sourceHeight;
    final renderedWidth = sourceWidth * scale;
    final renderedHeight = sourceHeight * scale;
    final cropX = (renderedWidth - size.width) / 2;
    final cropY = (renderedHeight - size.height) / 2;
    context.read<CameraCubit>().focus(
      FocusPoint(
        ((local.dx + cropX) / renderedWidth).clamp(0, 1),
        ((local.dy + cropY) / renderedHeight).clamp(0, 1),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (mounted && token == _focusToken) setState(() => _focusPoint = null);
    });
  }

  @override
  Widget build(BuildContext context) => MultiBlocListener(
    listeners: [
      BlocListener<CameraCubit, CameraState>(
        listenWhen: (a, b) => a.message != b.message && b.message != null,
        listener: (_, state) {
          _snack(state.message!);
          context.read<CameraCubit>().clearMessage();
        },
      ),
      BlocListener<PendingUploadsCubit, PendingUploadsState>(
        listenWhen: (a, b) => a.error != b.error && b.error != null,
        listener: (_, state) => _snack(state.error!),
      ),
    ],
    child: Scaffold(
      appBar: AppBar(
        title: const Text('CameraSync'),
        actions: [
          BlocBuilder<PendingUploadsCubit, PendingUploadsState>(
            builder: (context, state) => Badge(
              isLabelVisible: state.waitingCount > 0,
              label: Text('${state.waitingCount}'),
              child: IconButton(
                tooltip: 'Pending uploads',
                icon: const Icon(Icons.cloud_upload_outlined),
                onPressed: () {
                  context.read<PendingUploadsCubit>().refresh();
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const PendingUploadsScreen(),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: BlocBuilder<CameraCubit, CameraState>(
        builder: (context, state) => switch (state.phase) {
          CameraPhase.loading => const Center(
            child: CircularProgressIndicator(),
          ),
          CameraPhase.permissionDenied => _CameraProblem(
            icon: Icons.no_photography,
            title: 'Camera permission denied',
            detail: 'Camera access is required to take photos.',
            action: 'Try again',
            onPressed: context.read<CameraCubit>().initialize,
          ),
          CameraPhase.permissionPermanentlyDenied => _CameraProblem(
            icon: Icons.settings,
            title: 'Enable camera access',
            detail: 'Camera permission is disabled. Enable it in Android settings, then return and retry.',
            action: 'Open settings',
            onPressed: openAppSettings,
          ),
          CameraPhase.unavailable => const _CameraProblem(
            icon: Icons.camera_alt_outlined,
            title: 'No camera found',
            detail: 'This device does not expose an available camera.',
          ),
          CameraPhase.error => _CameraProblem(
            icon: Icons.error_outline,
            title: 'Camera unavailable',
            detail: state.message ?? 'The camera could not be started.',
            action: 'Retry',
            onPressed: context.read<CameraCubit>().initialize,
          ),
          CameraPhase.ready => _ready(context, state),
        },
      ),
    ),
  );

  Widget _ready(BuildContext context, CameraState state) => Column(
    children: [
      Expanded(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: (_) => context.read<CameraCubit>().beginScale(),
              onScaleUpdate: (details) {
                if (details.pointerCount > 1) {
                  context.read<CameraCubit>().updateScale(details.scale);
                }
              },
              onTapUp: (details) =>
                  _showFocus(details.localPosition, size, state.controller!),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _CoverCameraPreview(controller: state.controller!),
                  if (_focusPoint case final point?)
                    Positioned(
                      left: point.dx - 24,
                      top: point.dy - 24,
                      child: const IgnorePointer(
                        child: Icon(
                          Icons.filter_center_focus,
                          size: 48,
                          color: Colors.amber,
                        ),
                      ),
                    ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 10,
                    child: _ZoomControls(state: state),
                  ),
                ],
              ),
            );
          },
        ),
      ),
      if (state.stagedPaths.isNotEmpty) _CaptureTray(paths: state.stagedPaths),
      SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: state.stagedPaths.isEmpty
                    ? null
                    : () => _createBatch(state.stagedPaths),
                icon: const Icon(Icons.cloud_upload),
                label: Text(switch (state.stagedPaths.length) {
                  0 => 'Upload photos',
                  1 => 'Upload photo',
                  final count => 'Upload $count photos',
                }),
              ),
            ),
            const SizedBox(width: 18),
            IconButton.filled(
              tooltip: 'Take photo',
              iconSize: 34,
              onPressed: state.isCapturing
                  ? null
                  : context.read<CameraCubit>().capture,
              icon: state.isCapturing
                  ? const SizedBox.square(
                      dimension: 26,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    )
                  : const Icon(Icons.camera),
            ),
          ],
        ),
      ),
    ],
  );

  Future<void> _createBatch(List<String> paths) async {
    final batch = await context.read<PendingUploadsCubit>().createBatch(paths);
    if (batch == null || !mounted) return;
    context.read<CameraCubit>().unstage(paths);
    unawaited(context.read<SyncCubit>().retryNow(batchId: batch.id));
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PendingUploadsScreen()),
    );
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }
}

class _CoverCameraPreview extends StatelessWidget {
  const _CoverCameraPreview({required this.controller});
  final CameraController controller;
  @override
  Widget build(BuildContext context) => ClipRect(
    child: OverflowBox(
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: controller.value.previewSize!.height,
          height: controller.value.previewSize!.width,
          child: CameraPreview(controller),
        ),
      ),
    ),
  );
}

class _ZoomControls extends StatelessWidget {
  const _ZoomControls({required this.state});
  final CameraState state;
  @override
  Widget build(BuildContext context) {
    final presets = [
      0.5,
      1.0,
      2.0,
    ].where((zoom) => zoom >= state.minZoom && zoom <= state.maxZoom);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: presets
                  .map(
                    (zoom) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(
                          '${zoom == zoom.roundToDouble() ? zoom.toInt() : zoom}x',
                        ),
                        selected: (state.zoom - zoom).abs() < .05,
                        onSelected: (_) =>
                            context.read<CameraCubit>().setZoom(zoom),
                      ),
                    ),
                  )
                  .toList(),
            ),
            if (state.maxZoom > state.minZoom)
              Slider(
                min: state.minZoom,
                max: state.maxZoom,
                value: state.zoom.clamp(state.minZoom, state.maxZoom),
                label: '${state.zoom.toStringAsFixed(1)}x',
                onChanged: context.read<CameraCubit>().setZoom,
              ),
          ],
        ),
      ),
    );
  }
}

class _CaptureTray extends StatelessWidget {
  const _CaptureTray({required this.paths});
  final List<String> paths;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 92,
    child: ListView.separated(
      padding: const EdgeInsets.all(8),
      scrollDirection: Axis.horizontal,
      itemCount: paths.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (_, index) => Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.file(
              File(paths[index]),
              cacheWidth: (70 * MediaQuery.devicePixelRatioOf(context)).round(),
              width: 70,
              height: 76,
              fit: BoxFit.cover,
            ),
          ),
          Positioned(
            right: 0,
            child: InkWell(
              onTap: () =>
                  context.read<CameraCubit>().removeStaged(paths[index]),
              child: const CircleAvatar(
                radius: 11,
                backgroundColor: Colors.black87,
                child: Icon(
                  Icons.close,
                  size: 15,
                  semanticLabel: 'Remove photo',
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _CameraProblem extends StatelessWidget {
  const _CameraProblem({
    required this.icon,
    required this.title,
    required this.detail,
    this.action,
    this.onPressed,
  });
  final IconData icon;
  final String title, detail;
  final String? action;
  final Future<dynamic> Function()? onPressed;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64),
          const SizedBox(height: 16),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(detail, textAlign: TextAlign.center),
          if (action != null) ...[
            const SizedBox(height: 20),
            FilledButton(onPressed: onPressed, child: Text(action!)),
          ],
        ],
      ),
    ),
  );
}
