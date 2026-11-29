import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:sap_video_downloader/data/engines/extraction_engine.dart';
import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/data/models/platform_info.dart';
import 'package:sap_video_downloader/data/services/ytdlp_channel.dart';

typedef _JsonMap = Map<String, dynamic>;

class YtDlpEngine implements ExtractionEngine {
  @override
  String get name => 'yt-dlp';

  @override
  bool supports(PlatformInfo platform) {
    return platform.isSupported &&
        platform.platform != MediaPlatform.directMedia;
  }

  @override
  Future<MediaInfo> extract(PlatformInfo platform) async {
    try {
      final rawJson = await YtDlpChannel.extractInfoJson(platform.normalizedUrl);
      final _JsonMap data = jsonDecode(rawJson);

      if (data['has_drm'] == true) {
        throw const ExtractionException(
          type: ExtractionFailureType.drmProtected,
          message: 'This media is DRM-protected and cannot be downloaded.',
          engineName: 'yt-dlp',
        );
      }

      final formats = _parseFormats(data);
      if (formats.isEmpty) {
        throw const ExtractionException(
          type: ExtractionFailureType.failed,
          message: 'No downloadable non-DRM formats found.',
          engineName: 'yt-dlp',
        );
      }

      final durationRaw = data['duration'];
      final int? durationSec = durationRaw is num ? durationRaw.round() : null;

      return MediaInfo(
        originalUrl: platform.normalizedUrl,
        title: (data['title'] ?? 'Untitled Video').toString().trim(),
        thumbnailUrl: data['thumbnail']?.toString(),
        durationSeconds: durationSec,
        uploader: (data['uploader'] ?? data['channel'])?.toString(),
        platform: platform,
        engineUsed: name,
        formats: formats,
      );
    } on ExtractionException {
      rethrow;
    } on PlatformException catch (e) {
      throw _classifyError(e.message ?? e.code);
    } catch (e) {
      throw _classifyError(e.toString());
    }
  }

  List<MediaFormat> _parseFormats(_JsonMap data) {
    final List<_JsonMap> rawList = [];
    final dynamic rawFormats = data['formats'];
    if (rawFormats is List) {
      for (final item in rawFormats) {
        if (item is Map && item['has_drm'] != true) {
          rawList.add(_JsonMap.from(item));
        }
      }
    }

    _JsonMap? bestAudio;
    double bestAbr = -1;
    for (final f in rawList) {
      final vcodec = (f['vcodec'] ?? 'none').toString();
      final acodec = (f['acodec'] ?? 'none').toString();
      if (vcodec == 'none' && acodec != 'none') {
        final abr = (f['abr'] is num) ? (f['abr'] as num).toDouble() : 0.0;
        if (abr >= bestAbr) {
          bestAbr = abr;
          bestAudio = f;
        }
      }
    }

    final int? bestAudioSize = _readSize(bestAudio);
    final String? bestAudioId = bestAudio?['format_id']?.toString();
    final Map<int, MediaFormat> byHeight = {};

    for (final f in rawList) {
      final vcodec = (f['vcodec'] ?? 'none').toString();
      if (vcodec == 'none') continue;

      final height = (f['height'] is num) ? (f['height'] as num).toInt() : null;
      if (height == null || height < 144 || height > 2160) continue;

      final acodec = (f['acodec'] ?? 'none').toString();
      final hasAudio = acodec != 'none';
      final formatId = (f['format_id'] ?? '').toString();
      if (formatId.isEmpty) continue;

      final ext = (f['ext'] ?? 'mp4').toString().toLowerCase();
      final rawSize = _readSize(f);
      final totalSize = (!hasAudio && rawSize != null && bestAudioSize != null)
          ? rawSize + bestAudioSize
          : rawSize;

      final selector = hasAudio
          ? '$formatId/best[height<=$height]/best'
          : (bestAudioId != null
              ? '$formatId+$bestAudioId/bestvideo[height<=$height]+bestaudio/best[height<=$height]/best'
              : '$formatId/best[height<=$height]/best');

      final candidate = MediaFormat(
        formatId: formatId,
        qualityLabel: '${height}p',
        height: height,
        ext: hasAudio ? ext : 'mp4',
        isAudioOnly: false,
        fileSizeBytes: totalSize,
        directUrl: hasAudio ? f['url']?.toString() : null,
        ytDlpFormatSelector: selector,
        requiresFfmpeg: !hasAudio && bestAudioId != null,
        engineName: name,
        headers: _readHeaders(f['http_headers']),
      );

      final existing = byHeight[height];
      if (existing == null || _isBetterVideoCandidate(candidate, existing)) {
        byHeight[height] = candidate;
      }
    }

    final result = byHeight.values.toList()
      ..sort((a, b) => (b.height ?? 0).compareTo(a.height ?? 0));

    if (bestAudio != null && bestAudioId != null) {
      result.add(
        MediaFormat(
          formatId: 'audio_$bestAudioId',
          qualityLabel: 'MP3 Audio',
          ext: 'mp3',
          isAudioOnly: true,
          fileSizeBytes: bestAudioSize,
          directUrl: bestAudio['url']?.toString(),
          ytDlpFormatSelector: '$bestAudioId/bestaudio/best',
          requiresFfmpeg: true,
          engineName: name,
          headers: _readHeaders(bestAudio['http_headers']),
        ),
      );
    }

    return result;
  }

  bool _isBetterVideoCandidate(MediaFormat next, MediaFormat current) {
    if (!next.requiresFfmpeg && current.requiresFfmpeg) return true;
    if (next.requiresFfmpeg && !current.requiresFfmpeg) return false;
    if (next.ext == 'mp4' && current.ext != 'mp4') return true;
    return (next.fileSizeBytes ?? 0) > (current.fileSizeBytes ?? 0);
  }

  int? _readSize(_JsonMap? format) {
    if (format == null) return null;
    final exact = format['filesize'];
    if (exact is num && exact > 0) return exact.toInt();
    final approx = format['filesize_approx'];
    if (approx is num && approx > 0) return approx.toInt();
    return null;
  }

  Map<String, String> _readHeaders(dynamic raw) {
    if (raw is! Map) return const {};
    return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
  }

  ExtractionException _classifyError(String raw) {
    final msg = raw.toLowerCase();
    if (msg.contains('drm') || msg.contains('widevine') || msg.contains('fairplay')) {
      return const ExtractionException(
        type: ExtractionFailureType.drmProtected,
        message: 'This content is DRM-protected and cannot be downloaded.',
        engineName: 'yt-dlp',
      );
    }
    if (msg.contains('private video') || msg.contains('is private')) {
      return const ExtractionException(
        type: ExtractionFailureType.privateContent,
        message: 'This video is private and restricted by its owner.',
        engineName: 'yt-dlp',
      );
    }
    if (msg.contains('sign in') ||
        msg.contains('login required') ||
        msg.contains('members-only') ||
        msg.contains('authentication')) {
      return const ExtractionException(
        type: ExtractionFailureType.authRequired,
        message: 'This content requires login or account authorization.',
        engineName: 'yt-dlp',
      );
    }
    if (msg.contains('unable to download webpage') ||
        msg.contains('timed out') ||
        msg.contains('network')) {
      return const ExtractionException(
        type: ExtractionFailureType.networkError,
        message: 'Network error while fetching video information.',
        engineName: 'yt-dlp',
      );
    }
    final lines = raw
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final cleanMsg = lines.isEmpty
        ? 'Failed to extract video information.'
        : lines.lastWhere(
            (l) => l.contains('ERROR:') || l.contains('Exception') || l.length > 6,
            orElse: () => lines.last,
          );
    return ExtractionException(
      type: ExtractionFailureType.failed,
      message: cleanMsg.length > 260 ? '${cleanMsg.substring(0, 260)}...' : cleanMsg,
      engineName: 'yt-dlp',
    );
  }
}
