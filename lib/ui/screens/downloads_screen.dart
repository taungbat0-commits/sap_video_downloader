import 'package:flutter/material.dart';
import 'package:sap_video_downloader/core/theme/app_theme.dart';
import 'package:sap_video_downloader/data/models/download_task.dart';
import 'package:sap_video_downloader/data/services/download_manager.dart';
import 'package:sap_video_downloader/data/services/ytdlp_channel.dart';
import 'package:sap_video_downloader/ui/widgets/app_header.dart';

class DownloadsScreen extends StatelessWidget {
  final DownloadManager downloadManager;

  const DownloadsScreen({super.key, required this.downloadManager});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: downloadManager,
      builder: (context, _) {
        final tasks = downloadManager.tasks;
        final hasFinished = tasks.any((t) => !t.isActive && t.status != DownloadStatus.paused);

        return Column(
          children: [
            AppHeader(
              title: 'Downloads',
              subtitle: tasks.isEmpty
                  ? 'Active & recent download tasks'
                  : '${downloadManager.activeCount} active • ${tasks.length} total',
              trailing: hasFinished
                  ? IconButton(
                      tooltip: 'Clear finished',
                      onPressed: downloadManager.clearFinished,
                      icon: const Icon(
                        Icons.cleaning_services_rounded,
                        color: Colors.white,
                      ),
                    )
                  : null,
            ),
            Expanded(
              child: tasks.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.downloading_rounded,
                            size: 64,
                            color: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.3),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No downloads yet',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Paste a video link on Home to start',
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(context).textTheme.bodySmall?.color,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: tasks.length,
                      itemBuilder: (context, index) => _DownloadTaskCard(
                        task: tasks[index],
                        manager: downloadManager,
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _DownloadTaskCard extends StatelessWidget {
  final DownloadTask task;
  final DownloadManager manager;

  const _DownloadTaskCard({
    required this.task,
    required this.manager,
  });

  Color _statusColor(BuildContext context) {
    switch (task.status) {
      case DownloadStatus.completed:
        return const Color(0xFF10B981);
      case DownloadStatus.failed:
        return Theme.of(context).colorScheme.error;
      case DownloadStatus.paused:
        return const Color(0xFFF59E0B);
      case DownloadStatus.cancelled:
        return Colors.grey;
      case DownloadStatus.merging:
        return AppColors.pink;
      case DownloadStatus.queued:
      case DownloadStatus.downloading:
        return AppColors.blue;
    }
  }

  String _statusText() {
    switch (task.status) {
      case DownloadStatus.queued:
        return 'Queued...';
      case DownloadStatus.downloading:
        if (task.progress > 0) {
          final pct = (task.progress * 100).toStringAsFixed(0);
          final eta = (task.etaSeconds != null && task.etaSeconds! > 0)
              ? ' • ${task.etaSeconds}s left'
              : '';
          return 'Downloading $pct%$eta';
        }
        return task.statusDetail ?? 'Connecting...';
      case DownloadStatus.paused:
        final pct = task.progress >= 0
            ? ' ${(task.progress * 100).toStringAsFixed(0)}%'
            : '';
        return 'Paused$pct';
      case DownloadStatus.merging:
        return 'Processing & saving...';
      case DownloadStatus.completed:
        return task.displayPath ?? 'Saved to Downloads';
      case DownloadStatus.failed:
        return 'Failed';
      case DownloadStatus.cancelled:
        return 'Cancelled';
    }
  }

  Future<void> _open(BuildContext context) async {
    final uri = task.savedUri;
    if (uri == null || uri.isEmpty) return;
    final ok = await YtDlpChannel.openFile(uri, task.ext);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No app found to open this file')),
      );
    }
  }

  Future<void> _share(BuildContext context) async {
    final uri = task.savedUri;
    if (uri == null || uri.isEmpty) return;
    await YtDlpChannel.shareFile(uri, task.ext, task.title);
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _statusColor(context);
    final showProgressBar = task.isActive || task.status == DownloadStatus.paused;
    final double? barValue = (task.status == DownloadStatus.merging ||
            task.status == DownloadStatus.queued ||
            task.progress <= 0)
        ? null
        : task.progress.clamp(0.0, 1.0);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    task.isAudioOnly
                        ? Icons.audiotrack_rounded
                        : Icons.movie_rounded,
                    color: statusColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${task.platformName} • ${task.qualityLabel} • ${task.ext.toUpperCase()}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _statusText(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ),
                if (task.formattedBytes.isNotEmpty)
                  Text(
                    task.formattedBytes,
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ),
              ],
            ),
            if (showProgressBar) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: barValue,
                  minHeight: 6,
                  color: statusColor,
                  backgroundColor: statusColor.withValues(alpha: 0.15),
                ),
              ),
            ],
            if (task.status == DownloadStatus.failed &&
                task.errorMessage != null) ...[
              const SizedBox(height: 6),
              Text(
                task.errorMessage!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (task.status == DownloadStatus.downloading &&
                    task.supportsPauseResume)
                  TextButton.icon(
                    onPressed: () => manager.pause(task.id),
                    icon: const Icon(Icons.pause_rounded, size: 18),
                    label: const Text('Pause'),
                  ),
                if (task.status == DownloadStatus.paused)
                  TextButton.icon(
                    onPressed: () => manager.resume(task.id),
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Resume'),
                  ),
                if (task.status == DownloadStatus.failed)
                  TextButton.icon(
                    onPressed: () => manager.resume(task.id),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry'),
                  ),
                if (task.isActive || task.status == DownloadStatus.paused)
                  TextButton.icon(
                    onPressed: () => manager.cancel(task.id),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('Cancel'),
                  ),
                if (task.status == DownloadStatus.completed) ...[
                  TextButton.icon(
                    onPressed: () => _open(context),
                    icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
                    label: const Text('Open'),
                  ),
                  TextButton.icon(
                    onPressed: () => _share(context),
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: const Text('Share'),
                  ),
                ],
                if (!task.isActive && task.status != DownloadStatus.paused)
                  IconButton(
                    tooltip: 'Remove from list',
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    onPressed: () => manager.removeTask(task.id),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
