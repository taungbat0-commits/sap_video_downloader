enum DownloadStatus {
  queued,
  downloading,
  paused,
  merging,
  completed,
  failed,
  cancelled,
}

class SavedFileResult {
  final String uri;
  final String displayPath;
  final String fileName;
  final int fileSize;

  const SavedFileResult({
    required this.uri,
    required this.displayPath,
    required this.fileName,
    required this.fileSize,
  });

  factory SavedFileResult.fromMap(Map<dynamic, dynamic> map) {
    return SavedFileResult(
      uri: (map['uri'] ?? '').toString(),
      displayPath: (map['displayPath'] ?? '').toString(),
      fileName: (map['fileName'] ?? '').toString(),
      fileSize: (map['fileSize'] as num?)?.toInt() ?? 0,
    );
  }
}

class DownloadTask {
  final String id;
  final String title;
  final String originalUrl;
  final String? thumbnailUrl;
  final String platformName;
  final String qualityLabel;
  final String ext;
  final bool isAudioOnly;
  final String? directUrl;
  final String? ytDlpFormatSelector;
  final bool requiresFfmpeg;
  final Map<String, String> headers;
  final DateTime createdAt;

  DownloadStatus status;
  double progress; // 0.0 to 1.0, or -1.0 if indeterminate
  int downloadedBytes;
  int? totalBytes;
  int? etaSeconds;
  String? tempFilePath;
  String? savedUri;
  String? displayPath;
  String? statusDetail;
  String? errorMessage;

  DownloadTask({
    required this.id,
    required this.title,
    required this.originalUrl,
    this.thumbnailUrl,
    required this.platformName,
    required this.qualityLabel,
    required this.ext,
    required this.isAudioOnly,
    this.directUrl,
    this.ytDlpFormatSelector,
    this.requiresFfmpeg = false,
    this.headers = const {},
    required this.createdAt,
    this.status = DownloadStatus.queued,
    this.progress = 0.0,
    this.downloadedBytes = 0,
    this.totalBytes,
    this.etaSeconds,
    this.tempFilePath,
    this.savedUri,
    this.displayPath,
    this.statusDetail,
    this.errorMessage,
  });

  bool get supportsPauseResume =>
      directUrl != null &&
      directUrl!.isNotEmpty &&
      !requiresFfmpeg &&
      (ytDlpFormatSelector == null || ytDlpFormatSelector!.isEmpty);

  bool get isActive =>
      status == DownloadStatus.queued ||
      status == DownloadStatus.downloading ||
      status == DownloadStatus.merging;

  String get formattedBytes {
    String fmt(int b) {
      const kb = 1024;
      const mb = kb * 1024;
      const gb = mb * 1024;
      if (b >= gb) return '${(b / gb).toStringAsFixed(2)} GB';
      if (b >= mb) return '${(b / mb).toStringAsFixed(1)} MB';
      if (b >= kb) return '${(b / kb).toStringAsFixed(0)} KB';
      return '$b B';
    }

    if (totalBytes != null && totalBytes! > 0) {
      return '${fmt(downloadedBytes)} / ${fmt(totalBytes!)}';
    }
    if (downloadedBytes > 0) {
      return fmt(downloadedBytes);
    }
    return '';
  }
}
