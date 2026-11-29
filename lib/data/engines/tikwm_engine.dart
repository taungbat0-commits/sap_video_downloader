import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:sap_video_downloader/data/engines/extraction_engine.dart';
import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/data/models/platform_info.dart';

class TikWmEngine implements ExtractionEngine {
  const TikWmEngine();
  static const _endpoint = 'https://www.tikwm.com/api/';
  static const _ua =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126.0 Mobile Safari/537.36';

  @override
  String get name => 'TikWM Fast API';

  @override
  bool supports(PlatformInfo platform) =>
      platform.isSupported && platform.platform == MediaPlatform.tiktok;

  String? _absUrl(dynamic raw) {
    final s = raw?.toString().trim() ?? '';
    if (s.isEmpty) return null;
    if (s.startsWith('http://') || s.startsWith('https://')) return s;
    if (s.startsWith('/')) return 'https://www.tikwm.com$s';
    return null;
  }

  int? _toInt(dynamic v) => v is num && v > 0 ? v.toInt() : null;

  @override
  Future<MediaInfo> extract(PlatformInfo platform) async {
    try {
      final resp = await http
          .post(
            Uri.parse(_endpoint),
            headers: const {'User-Agent': _ua, 'Accept': 'application/json'},
            body: {'url': platform.normalizedUrl, 'hd': '1'},
          )
          .timeout(const Duration(seconds: 12));

      if (resp.statusCode != 200) {
        throw ExtractionException(
          type: ExtractionFailureType.networkError,
          message: 'TikWM HTTP ${resp.statusCode}',
          engineName: name,
        );
      }

      final decoded = jsonDecode(resp.body);
      if (decoded is! Map || decoded['code'] != 0 || decoded['data'] is! Map) {
        final msg = (decoded is Map ? decoded['msg'] : null)?.toString() ??
            'TikWM returned no media';
        throw ExtractionException(
          type: ExtractionFailureType.failed,
          message: msg,
          engineName: name,
        );
      }

      final data = Map<String, dynamic>.from(decoded['data'] as Map);
      final hdUrl = _absUrl(data['hdplay']);
      final sdUrl = _absUrl(data['play']);
      final audioUrl = _absUrl(data['music']);
      final headers = const {'User-Agent': _ua};
      final formats = <MediaFormat>[];

      if (hdUrl != null) {
        formats.add(MediaFormat(
          formatId: 'tikwm_hd',
          qualityLabel: '1080p HD (No Watermark)',
          height: 1080,
          ext: 'mp4',
          isAudioOnly: false,
          fileSizeBytes: _toInt(data['hd_size']),
          directUrl: hdUrl,
          requiresFfmpeg: false,
          engineName: name,
          headers: headers,
        ));
      }

      if (sdUrl != null && sdUrl != hdUrl) {
        formats.add(MediaFormat(
          formatId: 'tikwm_sd',
          qualityLabel: '720p (No Watermark)',
          height: 720,
          ext: 'mp4',
          isAudioOnly: false,
          fileSizeBytes: _toInt(data['size']),
          directUrl: sdUrl,
          requiresFfmpeg: false,
          engineName: name,
          headers: headers,
        ));
      }

      if (audioUrl != null) {
        formats.add(MediaFormat(
          formatId: 'tikwm_mp3',
          qualityLabel: 'MP3 Audio',
          ext: 'mp3',
          isAudioOnly: true,
          directUrl: audioUrl,
          requiresFfmpeg: false,
          engineName: name,
          headers: headers,
        ));
      }

      if (formats.isEmpty) {
        throw ExtractionException(
          type: ExtractionFailureType.failed,
          message: 'No downloadable TikTok streams found.',
          engineName: name,
        );
      }

      final author = data['author'];
      final uploader = author is Map
          ? (author['nickname'] ?? author['unique_id'])?.toString()
          : null;
      final rawTitle = (data['title'] ?? '').toString().trim();

      return MediaInfo(
        originalUrl: platform.normalizedUrl,
        title: rawTitle.isEmpty ? 'TikTok Video' : rawTitle,
        thumbnailUrl: _absUrl(data['cover']),
        durationSeconds: _toInt(data['duration']),
        uploader: uploader,
        platform: platform,
        engineUsed: name,
        formats: formats,
      );
    } on ExtractionException {
      rethrow;
    } catch (e) {
      throw ExtractionException(
        type: ExtractionFailureType.networkError,
        message: e.toString(),
        engineName: name,
      );
    }
  }
}
