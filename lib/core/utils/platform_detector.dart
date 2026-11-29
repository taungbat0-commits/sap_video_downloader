import 'package:flutter/material.dart';
import 'package:sap_video_downloader/data/models/platform_info.dart';

class PlatformDetector {
  static final RegExp _urlRegex = RegExp(
    r'https?://[^\s]+',
    caseSensitive: false,
  );

  static const _directExtensions = [
    '.mp4',
    '.mp3',
    '.m4a',
    '.webm',
    '.mov',
    '.wav',
    '.aac',
  ];

  static const _streamExtensions = ['.m3u8', '.mpd'];

  static String? extractUrl(String raw) {
    final match = _urlRegex.firstMatch(raw.trim());
    return match?.group(0);
  }

  static PlatformInfo detect(String rawInput) {
    final extracted = extractUrl(rawInput);
    if (extracted == null) {
      return const PlatformInfo(
        platform: MediaPlatform.unknown,
        name: 'Invalid URL',
        icon: Icons.error_outline_rounded,
        color: Color(0xFF6B7280),
        normalizedUrl: '',
      );
    }

    final uri = Uri.tryParse(extracted);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return const PlatformInfo(
        platform: MediaPlatform.unknown,
        name: 'Invalid URL',
        icon: Icons.error_outline_rounded,
        color: Color(0xFF6B7280),
        normalizedUrl: '',
      );
    }

    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();

    if (_streamExtensions.any(path.endsWith)) {
      return PlatformInfo(
        platform: MediaPlatform.hlsDash,
        name: path.endsWith('.m3u8') ? 'HLS Stream' : 'DASH Stream',
        icon: Icons.stream_rounded,
        color: const Color(0xFF8B5CF6),
        normalizedUrl: extracted,
      );
    }

    if (_directExtensions.any(path.endsWith)) {
      return PlatformInfo(
        platform: MediaPlatform.directMedia,
        name: path.endsWith('.mp3') || path.endsWith('.m4a')
            ? 'Direct Audio'
            : 'Direct Video',
        icon: Icons.audio_file_rounded,
        color: const Color(0xFF0EA5E9),
        normalizedUrl: extracted,
      );
    }

    if (_matchesHost(host, ['tiktok.com', 'tiktokv.com'])) {
      return PlatformInfo(
        platform: MediaPlatform.tiktok,
        name: 'TikTok',
        icon: Icons.music_note_rounded,
        color: const Color(0xFFEC4899),
        normalizedUrl: extracted,
      );
    }

    if (_matchesHost(host, ['facebook.com', 'fb.watch', 'fb.com', 'fb.gg'])) {
      return PlatformInfo(
        platform: MediaPlatform.facebook,
        name: 'Facebook',
        icon: Icons.facebook_rounded,
        color: const Color(0xFF2563EB),
        normalizedUrl: extracted,
      );
    }

    if (_matchesHost(host, ['youtube.com', 'youtu.be', 'youtube-nocookie.com'])) {
      return PlatformInfo(
        platform: MediaPlatform.youtube,
        name: 'YouTube',
        icon: Icons.play_circle_fill_rounded,
        color: const Color(0xFFEF4444),
        normalizedUrl: extracted,
      );
    }

    if (_matchesHost(host, ['instagram.com', 'instagr.am'])) {
      return PlatformInfo(
        platform: MediaPlatform.instagram,
        name: 'Instagram',
        icon: Icons.camera_alt_rounded,
        color: const Color(0xFF9333EA),
        normalizedUrl: extracted,
      );
    }

    return PlatformInfo(
      platform: MediaPlatform.otherWeb,
      name: 'Web Video',
      icon: Icons.public_rounded,
      color: const Color(0xFF10B981),
      normalizedUrl: extracted,
    );
  }

  static bool _matchesHost(String host, List<String> domains) {
    for (final d in domains) {
      if (host == d || host.endsWith('.$d')) return true;
    }
    return false;
  }
}
