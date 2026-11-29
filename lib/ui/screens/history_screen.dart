import 'package:flutter/material.dart';
import 'package:sap_video_downloader/core/theme/app_theme.dart';
import 'package:sap_video_downloader/data/models/download_history_item.dart';
import 'package:sap_video_downloader/data/services/history_controller.dart';
import 'package:sap_video_downloader/data/services/ytdlp_channel.dart';
import 'package:sap_video_downloader/ui/widgets/app_header.dart';

class HistoryScreen extends StatelessWidget {
  final HistoryController historyController;

  const HistoryScreen({super.key, required this.historyController});

  Future<void> _confirmClearAll(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear History'),
        content: const Text(
          'Remove all records from history? Your downloaded files will stay on the phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await historyController.clearHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: historyController,
      builder: (context, _) {
        final items = historyController.items;
        return Column(
          children: [
            AppHeader(
              title: 'History',
              subtitle: items.isEmpty
                  ? 'Saved videos and audio files'
                  : '${items.length} saved item${items.length == 1 ? '' : 's'}',
              trailing: items.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear history',
                      onPressed: () => _confirmClearAll(context),
                      icon: const Icon(
                        Icons.delete_sweep_rounded,
                        color: Colors.white,
                      ),
                    )
                  : null,
            ),
            Expanded(
              child: historyController.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.history_rounded,
                                size: 64,
                                color: Theme.of(context)
                                    .colorScheme
                                    .primary
                                    .withValues(alpha: 0.3),
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'No download history yet',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Completed downloads will appear here',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.color,
                                ),
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: historyController.load,
                          child: ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: items.length,
                            itemBuilder: (context, index) => _HistoryCard(
                              item: items[index],
                              controller: historyController,
                            ),
                          ),
                        ),
            ),
          ],
        );
      },
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final DownloadHistoryItem item;
  final HistoryController controller;

  const _HistoryCard({required this.item, required this.controller});

  String _formatDate(DateTime dt) {
    final y = dt.year.toString();
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min';
  }

  Future<void> _open(BuildContext context) async {
    final ok = await YtDlpChannel.openFile(item.savedUri, item.ext);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('File not found or no compatible app')),
      );
    }
  }

  Future<void> _share(BuildContext context) async {
    final ok = await YtDlpChannel.shareFile(item.savedUri, item.ext, item.title);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to share this file')),
      );
    }
  }

  Future<void> _confirmDelete(BuildContext context) async {
    bool deleteFromDevice = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Delete Item'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteFromDevice,
                onChanged: (v) => setState(() => deleteFromDevice = v ?? false),
                title: const Text('Also delete file from phone storage'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      await controller.deleteItem(item, deleteFileOnDevice: deleteFromDevice);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 72,
                    height: 54,
                    child: item.thumbnailUrl != null &&
                            item.thumbnailUrl!.isNotEmpty
                        ? Image.network(
                            item.thumbnailUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _ThumbIcon(
                              isAudio: item.isAudioOnly,
                            ),
                          )
                        : _ThumbIcon(isAudio: item.isAudioOnly),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${item.platformName} • ${item.qualityLabel} • ${item.formattedSize}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatDate(item.downloadedAt),
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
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
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  onPressed: () => _confirmDelete(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ThumbIcon extends StatelessWidget {
  final bool isAudio;

  const _ThumbIcon({required this.isAudio});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
      child: Icon(
        isAudio ? Icons.audiotrack_rounded : Icons.movie_rounded,
        color: Colors.white,
        size: 26,
      ),
    );
  }
}
