import 'package:flutter/material.dart';

enum MediaPlatform {
  tiktok,
  facebook,
  youtube,
  instagram,
  directMedia,
  hlsDash,
  otherWeb,
  unknown,
}

class PlatformInfo {
  final MediaPlatform platform;
  final String name;
  final IconData icon;
  final Color color;
  final String normalizedUrl;

  const PlatformInfo({
    required this.platform,
    required this.name,
    required this.icon,
    required this.color,
    required this.normalizedUrl,
  });

  bool get isSupported => platform != MediaPlatform.unknown;
}
