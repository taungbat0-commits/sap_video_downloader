import 'package:http/http.dart' as http;
import 'package:sap_video_downloader/data/engines/extraction_engine.dart';
import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/data/models/platform_info.dart';

class DirectMediaEngine implements ExtractionEngine {
  @override
  String get name => 'Direct Media';

  @override
  bool supports(PlatformInfo platform) {
    return platform.platform == MediaPlatform.directMedia ||
        platform.platform == MediaPlatform.otherWeb;
  }

  @override
  Future<MediaInfo> extract(PlatformInfo platform) async {
    final uri = Uri.tryParse(platform.normalizedUrl);
    if (uri == null) {
      throw const ExtractionException(
        type: ExtractionFailureType.unsupported,
        message: 'Invalid direct media URL.',
        engineName: 'Direct Media',
      );
    }

    try {
      var response = await http
          .head(uri)
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 405 || response.statusCode == 501) {
        response = await http
            .get(uri, headers: const {'Range': 'bytes=0-0'})
            .timeout(const Duration(seconds: 12));
      }

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const ExtractionException(
          type: ExtractionFailureType.authRequired,
          message: 'Access denied (HTTP 401/403). Authorization is required.',
          engineName: 'Direct Media',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 400) {
        throw ExtractionException(
          type: ExtractionFailureType.failed,
          message: 'Server returned HTTP ${response.statusCode}.',
          engineName: name,
        );
      }

      final contentType = (response.headers['content-type'] ?? '')
          .split(';')
          .first
          .trim()
          .toLowerCase();

      final ext = _resolveExtension(contentType, uri.path);
      if (ext == null) {
        throw const ExtractionException(
          type: ExtractionFailureType.unsupported,
          message: 'URL does not point to a direct MP4/MP3 media file.',
          engineName: 'Direct Media',
        );
      }

      final isAudio = const {'mp3', 'm4a', 'wav', 'aac', 'ogg'}.contains(ext);
      final sizeBytes = _parseContentLength(response.headers);
      final title = _extractTitle(response.headers, uri, ext);

      final format = MediaFormat(
        formatId: 'direct_$ext',
        qualityLabel: isAudio ? '${ext.toUpperCase()} Audio' : 'Original ${ext.toUpperCase()}',
        ext: ext,
        isAudioOnly: isAudio,
        fileSizeBytes: sizeBytes,
        directUrl: platform.normalizedUrl,
        requiresFfmpeg: false,
        engineName: name,
      );

      return MediaInfo(
        originalUrl: platform.normalizedUrl,
        title: title,
        platform: platform,
        engineUsed: name,
        formats: [format],
      );
    } on ExtractionException {
      rethrow;
    } catch (e) {
      throw ExtractionException(
        type: ExtractionFailureType.networkError,
        message: 'Failed to inspect direct media URL: $e',
        engineName: name,
      );
    }
  }

  String? _resolveExtension(String contentType, String path) {
    const mimeMap = {
      'video/mp4': 'mp4',
      'video/webm': 'webm',
      'video/quicktime': 'mov',
      'audio/mpeg': 'mp3',
      'audio/mp3': 'mp3',
      'audio/mp4': 'm4a',
      'audio/aac': 'aac',
      'audio/wav': 'wav',
      'audio/ogg': 'ogg',
    };
    if (mimeMap.containsKey(contentType)) return mimeMap[contentType];

    final lowerPath = path.toLowerCase();
    for (final ext in const ['mp4', 'mp3', 'm4a', 'webm', 'mov', 'wav', 'aac']) {
      if (lowerPath.endsWith('.$ext')) return ext;
    }
    return null;
  }

  int? _parseContentLength(Map<String, String> headers) {
    final contentRange = headers['content-range'];
    if (contentRange != null && contentRange.contains('/')) {
      final total = int.tryParse(contentRange.split('/').last.trim());
      if (total != null && total > 0) return total;
    }
    final length = int.tryParse(headers['content-length'] ?? '');
    return (length != null && length > 0) ? length : null;
  }

  String _extractTitle(Map<String, String> headers, Uri uri, String ext) {
    final disposition = headers['content-disposition'] ?? '';
    final match = RegExp(r'filename="?([^";]+)"?').firstMatch(disposition);
    final rawName = match?.group(1) ??
        (uri.pathSegments.isNotEmpty ? uri.pathSegments.last : 'media.$ext');
    final decoded = Uri.decodeComponent(rawName);
    final dot = decoded.lastIndexOf('.');
    final base = dot > 0 ? decoded.substring(0, dot) : decoded;
    return base.trim().isEmpty ? 'Direct Media' : base.trim();
  }
}
