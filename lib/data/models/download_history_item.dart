import 'package:sap_video_downloader/data/models/download_task.dart';

class DownloadHistoryItem {
  final int? id;
  final String title;
  final String originalUrl;
  final String? thumbnailUrl;
  final String platformName;
  final String qualityLabel;
  final String ext;
  final bool isAudioOnly;
  final int fileSizeBytes;
  final String savedUri;
  final String displayPath;
  final DateTime downloadedAt;

  const DownloadHistoryItem({
    this.id,
    required this.title,
    required this.originalUrl,
    this.thumbnailUrl,
    required this.platformName,
    required this.qualityLabel,
    required this.ext,
    required this.isAudioOnly,
    required this.fileSizeBytes,
    required this.savedUri,
    required this.displayPath,
    required this.downloadedAt,
  });

  factory DownloadHistoryItem.fromTask(DownloadTask task) {
    return DownloadHistoryItem(
      title: task.title,
      originalUrl: task.originalUrl,
      thumbnailUrl: task.thumbnailUrl,
      platformName: task.platformName,
      qualityLabel: task.qualityLabel,
      ext: task.ext,
      isAudioOnly: task.isAudioOnly,
      fileSizeBytes: task.totalBytes ?? task.downloadedBytes,
      savedUri: task.savedUri ?? '',
      displayPath: task.displayPath ?? '',
      downloadedAt: DateTime.now(),
    );
  }

  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'original_url': originalUrl,
      'thumbnail_url': thumbnailUrl,
      'platform_name': platformName,
      'quality_label': qualityLabel,
      'ext': ext,
      'is_audio_only': isAudioOnly ? 1 : 0,
      'file_size_bytes': fileSizeBytes,
      'saved_uri': savedUri,
      'display_path': displayPath,
      'downloaded_at': downloadedAt.millisecondsSinceEpoch,
    };
  }

  factory DownloadHistoryItem.fromMap(Map<String, Object?> map) {
    return DownloadHistoryItem(
      id: map['id'] as int?,
      title: (map['title'] ?? 'Untitled').toString(),
      originalUrl: (map['original_url'] ?? '').toString(),
      thumbnailUrl: map['thumbnail_url'] as String?,
      platformName: (map['platform_name'] ?? 'Web').toString(),
      qualityLabel: (map['quality_label'] ?? '').toString(),
      ext: (map['ext'] ?? 'mp4').toString(),
      isAudioOnly: (map['is_audio_only'] as int? ?? 0) == 1,
      fileSizeBytes: (map['file_size_bytes'] as int?) ?? 0,
      savedUri: (map['saved_uri'] ?? '').toString(),
      displayPath: (map['display_path'] ?? '').toString(),
      downloadedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['downloaded_at'] as int?) ?? 0,
      ),
    );
  }

  String get formattedSize {
    if (fileSizeBytes <= 0) return 'Unknown size';
    const kb = 1024;
    const mb = kb * 1024;
    const gb = mb * 1024;
    if (fileSizeBytes >= gb) return '${(fileSizeBytes / gb).toStringAsFixed(2)} GB';
    if (fileSizeBytes >= mb) return '${(fileSizeBytes / mb).toStringAsFixed(1)} MB';
    if (fileSizeBytes >= kb) return '${(fileSizeBytes / kb).toStringAsFixed(0)} KB';
    return '$fileSizeBytes B';
  }
}
