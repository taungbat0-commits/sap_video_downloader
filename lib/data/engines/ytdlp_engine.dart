import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:sap_video_downloader/data/engines/extraction_engine.dart';
import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/data/models/platform_info.dart';
import 'package:sap_video_downloader/data/services/ytdlp_channel.dart';

typedef _JsonMap = Map<String, dynamic>;

class YtDlpEngine implements ExtractionEngine {
  static const _skipExts = {
    'mhtml',
    'jpg',
    'jpeg',
    'png',
    'webp',
    'vtt',
    'srt',
    'ttml',
    'srv1',
    'srv2',
    'srv3',
  };

  static const _audioOnlyExts = {
    'm4a',
    'mp3',
    'opus',
    'ogg',
    'wav',
    'aac',
    'flac',
    'weba',
  };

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
      final rawVcodec = f['vcodec']?.toString();
      final rawAcodec = f['acodec']?.toString();
      final ext = (f['ext'] ?? '').toString().toLowerCase();
      final isAudioOnly =
          (rawVcodec == 'none' && rawAcodec != 'none') ||
          (rawVcodec == null && _audioOnlyExts.contains(ext));
      if (isAudioOnly) {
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
    final List<({double rank, MediaFormat format})> unlabeledVideos = [];

    for (final f in rawList) {
      final ext = (f['ext'] ?? 'mp4').toString().toLowerCase();
      final protocol = (f['protocol'] ?? '').toString().toLowerCase();
      if (_skipExts.contains(ext) ||
          protocol == 'mhtml' ||
          protocol == 'storyboard') {
        continue;
      }

      final rawVcodec = f['vcodec']?.toString();
      if (rawVcodec == 'none') continue;
      if (rawVcodec == null && _audioOnlyExts.contains(ext)) continue;

      final formatId = (f['format_id'] ?? '').toString();
      if (formatId.isEmpty) continue;

      final rawAcodec = f['acodec']?.toString();
      final hasAudio = rawAcodec != 'none';
      final rawUrl = f['url']?.toString();
      final isDirectHttp = _isDirectHttpUrl(rawUrl, protocol, ext);
      final safeExt = (ext.isEmpty || ext == 'm3u8' || !hasAudio) ? 'mp4' : ext;

      final rawSize = _readSize(f);
      final totalSize = (!hasAudio && rawSize != null && bestAudioSize != null)
          ? rawSize + bestAudioSize
          : rawSize;

      final height = _inferHeight(f);

      if (height != null) {
        final selector = hasAudio
            ? '$formatId/best[height<=$height]/best'
            : (bestAudioId != null
                ? '$formatId+$bestAudioId/bestvideo[height<=$height]+bestaudio/best[height<=$height]/best'
                : '$formatId/best[height<=$height]/best');

        final candidate = MediaFormat(
          formatId: formatId,
          qualityLabel: '${height}p',
          height: height,
          ext: safeExt,
          isAudioOnly: false,
          fileSizeBytes: totalSize,
          directUrl: (hasAudio && isDirectHttp) ? rawUrl : null,
          ytDlpFormatSelector: selector,
          requiresFfmpeg: !hasAudio && bestAudioId != null,
          engineName: name,
          headers: _readHeaders(f['http_headers']),
        );

        final existing = byHeight[height];
        if (existing == null || _isBetterVideoCandidate(candidate, existing)) {
          byHeight[height] = candidate;
        }
      } else {
        final label = _unlabeledQualityLabel(f, formatId, safeExt);
        final selector = hasAudio
            ? '$formatId/best'
            : (bestAudioId != null ? '$formatId+$bestAudioId/best' : '$formatId/best');

        final candidate = MediaFormat(
          formatId: formatId,
          qualityLabel: label,
          height: null,
          ext: safeExt,
          isAudioOnly: false,
          fileSizeBytes: totalSize,
          directUrl: (hasAudio && isDirectHttp) ? rawUrl : null,
          ytDlpFormatSelector: selector,
          requiresFfmpeg: !hasAudio && bestAudioId != null,
          engineName: name,
          headers: _readHeaders(f['http_headers']),
        );

        unlabeledVideos.add((
          rank: _unlabeledRank(f, formatId, isDirectHttp),
          format: candidate,
        ));
      }
    }

    final result = byHeight.values.toList()
      ..sort((a, b) => (b.height ?? 0).compareTo(a.height ?? 0));

    if (result.isEmpty && unlabeledVideos.isNotEmpty) {
      unlabeledVideos.sort((a, b) => b.rank.compareTo(a.rank));
      final seenLabels = <String>{};
      for (final item in unlabeledVideos) {
        if (seenLabels.add(item.format.qualityLabel)) {
          result.add(item.format);
        }
      }
    }

    if (result.isEmpty && (rawList.isNotEmpty || data['url'] != null)) {
      final topUrl = data['url']?.toString();
      final topProto = (data['protocol'] ?? '').toString().toLowerCase();
      final topExt = (data['ext'] ?? 'mp4').toString().toLowerCase();
      if (!_skipExts.contains(topExt)) {
        final isDirect = _isDirectHttpUrl(topUrl, topProto, topExt);
        result.add(
          MediaFormat(
            formatId: (data['format_id'] ?? 'best').toString(),
            qualityLabel: 'Best Quality',
            ext: (topExt.isEmpty || topExt == 'm3u8') ? 'mp4' : topExt,
            isAudioOnly: false,
            fileSizeBytes: _readSize(data),
            directUrl: isDirect ? topUrl : null,
            ytDlpFormatSelector: 'bestvideo+bestaudio/best',
            requiresFfmpeg: false,
            engineName: name,
            headers: _readHeaders(data['http_headers']),
          ),
        );
      }
    }

    if (bestAudio != null && bestAudioId != null) {
      final audioUrl = bestAudio['url']?.toString();
      final audioProto = (bestAudio['protocol'] ?? '').toString().toLowerCase();
      final audioExt = (bestAudio['ext'] ?? 'm4a').toString().toLowerCase();
      final isDirectAudio = _isDirectHttpUrl(audioUrl, audioProto, audioExt);
      result.add(
        MediaFormat(
          formatId: 'audio_$bestAudioId',
          qualityLabel: 'MP3 Audio',
          ext: 'mp3',
          isAudioOnly: true,
          fileSizeBytes: bestAudioSize,
          directUrl: isDirectAudio ? audioUrl : null,
          ytDlpFormatSelector: '$bestAudioId/bestaudio/best',
          requiresFfmpeg: true,
          engineName: name,
          headers: _readHeaders(bestAudio['http_headers']),
        ),
      );
    }

    return result;
  }

  bool _isDirectHttpUrl(String? url, String protocol, String ext) {
    if (url == null || url.isEmpty) return false;
    if (protocol.isNotEmpty && protocol != 'http' && protocol != 'https') {
      return false;
    }
    final lower = url.toLowerCase();
    if (lower.contains('.m3u8') || lower.contains('.mpd') || ext == 'm3u8') {
      return false;
    }
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  int? _inferHeight(_JsonMap f) {
    final h = f['height'];
    if (h is num && h >= 144 && h <= 2160) return h.toInt();

    for (final key in ['resolution', 'format_note', 'format_id', 'format']) {
      final s = f[key]?.toString() ?? '';
      if (s.isEmpty) continue;
      final pMatch = RegExp(r'(\d{3,4})p\b', caseSensitive: false).firstMatch(s);
      if (pMatch != null) {
        final v = int.tryParse(pMatch.group(1)!);
        if (v != null && v >= 144 && v <= 2160) return v;
      }
      final xMatch = RegExp(r'\d{3,4}x(\d{3,4})', caseSensitive: false).firstMatch(s);
      if (xMatch != null) {
        final v = int.tryParse(xMatch.group(1)!);
        if (v != null && v >= 144 && v <= 2160) return v;
      }
    }
    return null;
  }

  String _unlabeledQualityLabel(_JsonMap f, String formatId, String ext) {
    final note = (f['format_note'] ?? '').toString().trim();
    final raw = note.isNotEmpty ? note : formatId;
    final lower = raw.toLowerCase();
    if (lower.contains('high')) return 'High (${ext.toUpperCase()})';
    if (lower.contains('med')) return 'Medium (${ext.toUpperCase()})';
    if (lower.contains('low')) return 'Low (${ext.toUpperCase()})';
    if (raw.length <= 18) return raw;
    return 'Video (${ext.toUpperCase()})';
  }

  double _unlabeledRank(_JsonMap f, String formatId, bool isDirectHttp) {
    double score = isDirectHttp ? 1000 : 0;
    final lower = '${f['format_note'] ?? ''} $formatId'.toLowerCase();
    if (lower.contains('high')) score += 500;
    if (lower.contains('med')) score += 250;
    if (lower.contains('low')) score += 100;
    if (f['tbr'] is num) score += (f['tbr'] as num).toDouble();
    if (f['quality'] is num) score += (f['quality'] as num).toDouble() * 50;
    return score;
  }

  bool _isBetterVideoCandidate(MediaFormat next, MediaFormat current) {
    if (!next.requiresFfmpeg && current.requiresFfmpeg) return true;
    if (next.requiresFfmpeg && !current.requiresFfmpeg) return false;
    final nextDirect = next.directUrl != null;
    final currDirect = current.directUrl != null;
    if (nextDirect && !currDirect) return true;
    if (!nextDirect && currDirect) return false;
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
