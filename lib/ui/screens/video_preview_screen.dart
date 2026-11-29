import 'package:flutter/material.dart';
import 'package:sap_video_downloader/core/theme/app_theme.dart';
import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/ui/widgets/gradient_button.dart';

class VideoPreviewScreen extends StatefulWidget {
  final MediaInfo mediaInfo;
  final Future<void> Function(MediaInfo info, MediaFormat format)? onDownload;

  const VideoPreviewScreen({
    super.key,
    required this.mediaInfo,
    this.onDownload,
  });

  @override
  State<VideoPreviewScreen> createState() => _VideoPreviewScreenState();
}

class _VideoPreviewScreenState extends State<VideoPreviewScreen> {
  late MediaFormat _selectedFormat;
  bool _showAudioOnly = false;
  bool _startingDownload = false;

  List<MediaFormat> get _videoFormats =>
      widget.mediaInfo.formats.where((f) => !f.isAudioOnly).toList();

  List<MediaFormat> get _audioFormats =>
      widget.mediaInfo.formats.where((f) => f.isAudioOnly).toList();

  List<MediaFormat> get _visibleFormats =>
      _showAudioOnly ? _audioFormats : _videoFormats;

  @override
  void initState() {
    super.initState();
    if (_videoFormats.isNotEmpty) {
      _showAudioOnly = false;
      _selectedFormat = _videoFormats.first;
    } else {
      _showAudioOnly = true;
      _selectedFormat = widget.mediaInfo.formats.first;
    }
  }

  void _switchTab(bool audioOnly) {
    final target = audioOnly ? _audioFormats : _videoFormats;
    if (target.isEmpty) return;
    setState(() {
      _showAudioOnly = audioOnly;
      _selectedFormat = target.first;
    });
  }

  Future<void> _handleDownload() async {
    if (_startingDownload) return;
    setState(() => _startingDownload = true);
    try {
      if (widget.onDownload != null) {
        await widget.onDownload!(widget.mediaInfo, _selectedFormat);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Selected ${_selectedFormat.qualityLabel} (${_selectedFormat.ext.toUpperCase()}) • ${_selectedFormat.formattedSize}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _startingDownload = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.mediaInfo;
    final hasBothTypes = _videoFormats.isNotEmpty && _audioFormats.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Video Preview'),
        centerTitle: false,
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                _ThumbnailCard(info: info),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Text(
                      'Available Formats',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'Engine: ${info.engineUsed}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                  ],
                ),
                if (hasBothTypes) ...[
                  const SizedBox(height: 12),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('Video (MP4)'),
                        icon: Icon(Icons.videocam_rounded),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text('Audio (MP3)'),
                        icon: Icon(Icons.audiotrack_rounded),
                      ),
                    ],
                    selected: {_showAudioOnly},
                    onSelectionChanged: (s) => _switchTab(s.first),
                  ),
                ],
                const SizedBox(height: 12),
                ..._visibleFormats.map(
                  (format) => _FormatTile(
                    format: format,
                    selected: format.formatId == _selectedFormat.formatId,
                    onTap: () => setState(() => _selectedFormat = format),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SizedBox(
                width: double.infinity,
                child: GradientButton(
                  label:
                      'Download ${_selectedFormat.qualityLabel} • ${_selectedFormat.formattedSize}',
                  icon: Icons.download_rounded,
                  isLoading: _startingDownload,
                  onPressed: _handleDownload,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThumbnailCard extends StatelessWidget {
  final MediaInfo info;

  const _ThumbnailCard({required this.info});

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (info.thumbnailUrl != null && info.thumbnailUrl!.isNotEmpty)
                  Image.network(
                    info.thumbnailUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _ThumbnailFallback(info: info),
                  )
                else
                  _ThumbnailFallback(info: info),
                Positioned(
                  left: 12,
                  top: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(info.platform.icon, size: 14, color: Colors.white),
                        const SizedBox(width: 5),
                        Text(
                          info.platform.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      info.formattedDuration,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  info.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (info.uploader != null && info.uploader!.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.person_outline_rounded, size: 15),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          info.uploader!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context).textTheme.bodySmall?.color,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThumbnailFallback extends StatelessWidget {
  final MediaInfo info;

  const _ThumbnailFallback({required this.info});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
      child: Center(
        child: Icon(info.platform.icon, size: 54, color: Colors.white),
      ),
    );
  }
}

class _FormatTile extends StatelessWidget {
  final MediaFormat format;
  final bool selected;
  final VoidCallback onTap;

  const _FormatTile({
    required this.format,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? primary : Colors.transparent,
          width: 2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: (selected ? primary : AppColors.blue)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  format.isAudioOnly
                      ? Icons.audiotrack_rounded
                      : Icons.high_quality_rounded,
                  color: selected ? primary : AppColors.blue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          format.qualityLabel,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.pink.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            format.ext.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.pink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      format.requiresFfmpeg
                          ? '${format.formattedSize} • Merged with FFmpeg'
                          : format.formattedSize,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? primary : Colors.grey,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
