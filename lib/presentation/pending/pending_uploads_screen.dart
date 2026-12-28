import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/batch.dart';
import '../../domain/entities/upload_status.dart';
import '../sync/sync_cubit.dart';
import 'pending_uploads_cubit.dart';

class PendingUploadsScreen extends StatelessWidget {
  const PendingUploadsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Uploads'),
      actions: [
        BlocSelector<PendingUploadsCubit, PendingUploadsState, bool>(
          selector: (queue) => queue.uploadedCount > 0,
          builder: (context, hasUploaded) => IconButton(
            tooltip: 'Clear uploaded',
            icon: const Icon(Icons.clear_all),
            onPressed: hasUploaded
                ? context.read<PendingUploadsCubit>().clearUploaded
                : null,
          ),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: BlocBuilder<PendingUploadsCubit, PendingUploadsState>(
      builder: (context, queue) {
        if (queue.loading) {
          return const Center(child: CircularProgressIndicator());
        }
        if (queue.error != null && queue.batches.isEmpty) {
          return _InlineError(
            message: queue.error!,
            onRetry: context.read<PendingUploadsCubit>().refresh,
          );
        }
        return Column(
          children: [
            _QueueSummary(queue: queue),
            if (queue.error != null)
              _InlineError(
                message: queue.error!,
                onRetry: context.read<PendingUploadsCubit>().refresh,
              ),
            Expanded(
              child: queue.batches.isEmpty
                  ? const _EmptyQueue()
                  : RefreshIndicator(
                      onRefresh: () async {
                        final pendingCubit = context
                            .read<PendingUploadsCubit>();
                        final syncCubit = context.read<SyncCubit>();
                        await pendingCubit.refresh();
                        await syncCubit.retryNow();
                      },
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                        itemCount: queue.batches.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, index) =>
                            _BatchCard(batch: queue.batches[index]),
                      ),
                    ),
            ),
          ],
        );
      },
    ),
  );
}

class _QueueSummary extends StatelessWidget {
  const _QueueSummary({required this.queue});
  final PendingUploadsState queue;
  @override
  Widget build(BuildContext context) => BlocBuilder<SyncCubit, SyncState>(
    builder: (context, sync) {
      final waiting = queue.waitingCount;
      return Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _Metric(value: '$waiting', label: 'Waiting'),
                ),
                Expanded(
                  child: _Metric(
                    value: '${queue.uploadedCount}',
                    label: 'Uploaded',
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: sync.syncing || waiting == 0
                      ? null
                      : context.read<SyncCubit>().retryNow,
                  icon: sync.syncing
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync),
                  label: Text(sync.syncing ? 'Uploading' : 'Retry all'),
                ),
              ],
            ),
            if (sync.error != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      sync.error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: context.read<SyncCubit>().clearError,
                    icon: const Icon(Icons.close),
                    tooltip: 'Dismiss',
                  ),
                ],
              ),
            ],
          ],
        ),
      );
    },
  );
}

class _Metric extends StatelessWidget {
  const _Metric({required this.value, required this.label});
  final String value, label;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: Theme.of(context).textTheme.headlineSmall),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _BatchCard extends StatelessWidget {
  const _BatchCard({required this.batch});
  final Batch batch;
  @override
  Widget build(BuildContext context) => BlocBuilder<SyncCubit, SyncState>(
    builder: (context, sync) {
      final color = _statusColor(batch.status);
      final progress = sync.progressByBatch[batch.id];
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      batch.images.length == 1
                          ? Icons.image_outlined
                          : Icons.collections_outlined,
                      color: color,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          batch.images.length == 1
                              ? 'Single photo'
                              : 'Batch ${batch.id.substring(0, 8)}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          '${batch.images.length} image${batch.images.length == 1 ? '' : 's'} • ${DateFormat.yMMMd().add_jm().format(batch.createdAt.toLocal())}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  _StatusPill(label: _statusLabel(batch.status), color: color),
                ],
              ),
              if (batch.status == UploadStatus.uploading) ...[
                const SizedBox(height: 14),
                LinearProgressIndicator(value: progress?.fraction),
                const SizedBox(height: 6),
                Text(
                  progress == null
                      ? 'Preparing upload…'
                      : 'Uploading ${progress.completedImages} of ${progress.totalImages} images (${(progress.fraction * 100).round()}%)',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Attempts: ${batch.retryCount}${batch.lastAttemptAt == null ? '' : ' • ${DateFormat.MMMd().add_jm().format(batch.lastAttemptAt!.toLocal())}'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  if (batch.status.isRetryable)
                    TextButton.icon(
                      onPressed: sync.syncing
                          ? null
                          : () => context.read<SyncCubit>().retryNow(
                              batchId: batch.id,
                            ),
                      icon: const Icon(Icons.replay),
                      label: const Text('Retry'),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
    ),
  );
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.onRetry});
  final String message;
  final Future<void> Function() onRetry;
  @override
  Widget build(BuildContext context) => MaterialBanner(
    content: Text(message),
    leading: const Icon(Icons.error_outline),
    actions: [TextButton(onPressed: onRetry, child: const Text('Retry'))],
  );
}

String _statusLabel(UploadStatus status) => switch (status) {
  UploadStatus.pending => 'WAITING',
  UploadStatus.uploading => 'UPLOADING',
  UploadStatus.uploaded => 'UPLOADED',
  UploadStatus.failedNoInternet => 'OFFLINE',
  UploadStatus.failedLowBandwidth => 'RETRY NEEDED',
  UploadStatus.failedServerError => 'SERVER ERROR',
};
Color _statusColor(UploadStatus status) => switch (status) {
  UploadStatus.uploaded => Colors.green,
  UploadStatus.uploading => Colors.blue,
  UploadStatus.pending => Colors.orange,
  _ => Colors.redAccent,
};

class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue();
  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_done_outlined, size: 64),
          SizedBox(height: 12),
          Text(
            'Nothing waiting to upload',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 6),
          Text(
            'Capture one or more photos and create an upload.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}
