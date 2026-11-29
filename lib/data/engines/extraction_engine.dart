import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/data/models/platform_info.dart';

enum ExtractionFailureType {
  drmProtected,
  authRequired,
  privateContent,
  unsupported,
  networkError,
  failed,
}

class ExtractionException implements Exception {
  final ExtractionFailureType type;
  final String message;
  final String engineName;

  const ExtractionException({
    required this.type,
    required this.message,
    required this.engineName,
  });

  bool get blocksFallback =>
      type == ExtractionFailureType.drmProtected ||
      type == ExtractionFailureType.authRequired ||
      type == ExtractionFailureType.privateContent;

  @override
  String toString() => '[$engineName] $message';
}

abstract class ExtractionEngine {
  String get name;

  bool supports(PlatformInfo platform);

  Future<MediaInfo> extract(PlatformInfo platform);
}
