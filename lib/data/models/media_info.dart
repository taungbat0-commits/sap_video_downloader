import 'package:sap_video_downloader/data/models/platform_info.dart';

class MediaFormat {
  final String formatId;
  final String qualityLabel;
  final int? height;
  final String ext;
  final bool isAudioOnly;
  final int? fileSizeBytes;
  final String? directUrl;
  final String? ytDlpFormatSelector;
  final bool requiresFfmpeg;
  final String engineName;
  final Map<String, String> headers;

  const MediaFormat({
    required this.formatId,
    required this.qualityLabel,
    this.height,
    required this.ext,
    required this.isAudioOnly,
    this.fileSizeBytes,
    this.directUrl,
    this.ytDlpFormatSelector,
    this.requiresFfmpeg = false,
    required this.engineName,
    this.headers = const {},
  });

  String get formattedSize {
    final bytes = fileSizeBytes;
    if (bytes == null || bytes <= 0) return 'Unknown size';
    const kb = 1024;
    const mb = kb * 1024;
    const gb = mb * 1024;
    if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
    if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
    if (bytes >= kb) return '${(bytes / kb).toStringAsFixed(0)} KB';
    return '$bytes B';
  }
}

class MediaInfo {
  final String originalUrl;
  final String title;
  final String? thumbnailUrl;
  final int? durationSeconds;
  final String? uploader;
  final PlatformInfo platform;
  final String engineUsed;
  final List<MediaFormat> formats;

  const MediaInfo({
    required this.originalUrl,
    required this.title,
    this.thumbnailUrl,
    this.durationSeconds,
    this.uploader,
    required this.platform,
    required this.engineUsed,
    required this.formats,
  });

  String get formattedDuration {
    final total = durationSeconds;
    if (total == null || total <= 0) return '--:--';
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    final m = minutes.toString().padLeft(2, '0');
    final s = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$m:$s' : '$m:$s';
  }
}
