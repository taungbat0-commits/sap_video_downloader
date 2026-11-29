import 'package:flutter_test/flutter_test.dart';
import 'package:sap_video_downloader/core/utils/platform_detector.dart';
import 'package:sap_video_downloader/data/models/platform_info.dart';

void main() {
  test('PlatformDetector identifies YouTube and direct MP4 links', () {
    final yt = PlatformDetector.detect('https://youtu.be/dQw4w9WgXcQ');
    expect(yt.platform, MediaPlatform.youtube);
    expect(yt.isSupported, isTrue);

    final mp4 = PlatformDetector.detect('https://example.com/sample.mp4');
    expect(mp4.platform, MediaPlatform.directMedia);
    expect(mp4.isSupported, isTrue);
  });
}
