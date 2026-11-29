import 'package:http/http.dart' as http;
import 'package:sap_video_downloader/data/engines/extraction_engine.dart';
import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/data/models/platform_info.dart';

class HlsDashEngine implements ExtractionEngine {
  @override
  String get name => 'HLS/DASH';

  @override
  bool supports(PlatformInfo platform) {
    return platform.platform == MediaPlatform.hlsDash;
  }

  @override
  Future<MediaInfo> extract(PlatformInfo platform) async {
    final uri = Uri.tryParse(platform.normalizedUrl);
    if (uri == null) {
      throw const ExtractionException(
        type: ExtractionFailureType.unsupported,
        message: 'Invalid stream URL.',
        engineName: 'HLS/DASH',
      );
    }

    try {
      final response = await http
          .get(uri)
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const ExtractionException(
          type: ExtractionFailureType.authRequired,
          message: 'Stream requires authorization (HTTP 401/403).',
          engineName: 'HLS/DASH',
        );
      }

      if (response.statusCode != 200) {
        throw ExtractionException(
          type: ExtractionFailureType.failed,
          message: 'Stream server returned HTTP ${response.statusCode}.',
          engineName: name,
        );
      }

      final body = response.body;
      final isDash = uri.path.toLowerCase().endsWith('.mpd') ||
          body.contains('<MPD');

      if (_hasDrm(body, isDash)) {
        throw const ExtractionException(
          type: ExtractionFailureType.drmProtected,
          message: 'This stream is encrypted or DRM-protected and cannot be downloaded.',
          engineName: 'HLS/DASH',
        );
      }

      final formats = isDash
          ? _parseDash(body, uri)
          : _parseHls(body, uri);

      if (formats.isEmpty) {
        throw const ExtractionException(
          type: ExtractionFailureType.failed,
          message: 'No valid non-DRM media streams found in manifest.',
          engineName: 'HLS/DASH',
        );
      }

      final title = uri.pathSegments.isNotEmpty
          ? uri.pathSegments.last.replaceAll(RegExp(r'\.(m3u8|mpd)$', caseSensitive: false), '')
          : 'Media Stream';

      return MediaInfo(
        originalUrl: platform.normalizedUrl,
        title: title.trim().isEmpty ? 'Media Stream' : title.trim(),
        platform: platform,
        engineUsed: name,
        formats: formats,
      );
    } on ExtractionException {
      rethrow;
    } catch (e) {
      throw ExtractionException(
        type: ExtractionFailureType.networkError,
        message: 'Failed to inspect stream manifest: $e',
        engineName: name,
      );
    }
  }

  bool _hasDrm(String body, bool isDash) {
    final lower = body.toLowerCase();
    if (isDash) {
      return lower.contains('<contentprotection') ||
          lower.contains('widevine') ||
          lower.contains('playready') ||
          lower.contains('cenc');
    }
    if (lower.contains('sample-aes') ||
        lower.contains('fairplay') ||
        lower.contains('widevine') ||
        lower.contains('streamingkeydelivery')) {
      return true;
    }
    final keyMatch = RegExp(r'#EXT-X-KEY:.*METHOD=([A-Z0-9-]+)', caseSensitive: false)
        .firstMatch(body);
    if (keyMatch != null && keyMatch.group(1)?.toUpperCase() != 'NONE') {
      return true;
    }
    return false;
  }

  List<MediaFormat> _parseHls(String body, Uri baseUri) {
    final lines = body.split(RegExp(r'\r?\n'));
    final Map<int, MediaFormat> byHeight = {};

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (!line.startsWith('#EXT-X-STREAM-INF:')) continue;

      final resMatch = RegExp(r'RESOLUTION=\d+x(\d+)').firstMatch(line);
      final height = int.tryParse(resMatch?.group(1) ?? '');

      String? variantUrl;
      for (var j = i + 1; j < lines.length; j++) {
        final next = lines[j].trim();
        if (next.isEmpty || next.startsWith('#')) continue;
        variantUrl = baseUri.resolve(next).toString();
        break;
      }

      if (height != null && height >= 144 && height <= 2160 && variantUrl != null) {
        byHeight[height] = MediaFormat(
          formatId: 'hls_${height}p',
          qualityLabel: '${height}p',
          height: height,
          ext: 'mp4',
          isAudioOnly: false,
          directUrl: variantUrl,
          ytDlpFormatSelector: 'best[height<=$height]/best',
          requiresFfmpeg: true,
          engineName: name,
        );
      }
    }

    if (byHeight.isNotEmpty) {
      return byHeight.values.toList()
        ..sort((a, b) => (b.height ?? 0).compareTo(a.height ?? 0));
    }

    if (body.contains('#EXTM3U')) {
      return [
        MediaFormat(
          formatId: 'hls_auto',
          qualityLabel: 'HLS Stream (MP4)',
          ext: 'mp4',
          isAudioOnly: false,
          directUrl: baseUri.toString(),
          ytDlpFormatSelector: 'best',
          requiresFfmpeg: true,
          engineName: name,
        ),
      ];
    }

    return const [];
  }

  List<MediaFormat> _parseDash(String body, Uri baseUri) {
    final matches = RegExp(
      r'<Representation[^>]*height="(\d+)"',
      caseSensitive: false,
    ).allMatches(body);

    final heights = <int>{};
    for (final m in matches) {
      final h = int.tryParse(m.group(1) ?? '');
      if (h != null && h >= 144 && h <= 2160) heights.add(h);
    }

    if (heights.isEmpty) {
      return [
        MediaFormat(
          formatId: 'dash_auto',
          qualityLabel: 'DASH Stream (MP4)',
          ext: 'mp4',
          isAudioOnly: false,
          directUrl: baseUri.toString(),
          ytDlpFormatSelector: 'best',
          requiresFfmpeg: true,
          engineName: name,
        ),
      ];
    }

    final sorted = heights.toList()..sort((a, b) => b.compareTo(a));
    return sorted
        .map(
          (h) => MediaFormat(
            formatId: 'dash_${h}p',
            qualityLabel: '${h}p',
            height: h,
            ext: 'mp4',
            isAudioOnly: false,
            directUrl: baseUri.toString(),
            ytDlpFormatSelector: 'bestvideo[height<=$h]+bestaudio/best[height<=$h]',
            requiresFfmpeg: true,
            engineName: name,
          ),
        )
        .toList();
  }
}
