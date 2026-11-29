import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:sap_video_downloader/data/engines/extraction_engine.dart';
import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/data/models/platform_info.dart';

class OfficialApiEngine implements ExtractionEngine {
  @override
  String get name => 'Official API';

  @override
  bool supports(PlatformInfo platform) {
    return platform.platform == MediaPlatform.youtube ||
        platform.platform == MediaPlatform.tiktok;
  }

  @override
  Future<MediaInfo> extract(PlatformInfo platform) async {
    final endpoint = _oEmbedEndpoint(platform);
    if (endpoint == null) {
      throw const ExtractionException(
        type: ExtractionFailureType.unsupported,
        message: 'No public official API endpoint available for this platform.',
        engineName: 'Official API',
      );
    }

    try {
      final response = await http
          .get(endpoint)
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const ExtractionException(
          type: ExtractionFailureType.privateContent,
          message: 'Official API denied access: content is private or restricted.',
          engineName: 'Official API',
        );
      }

      if (response.statusCode != 200) {
        throw ExtractionException(
          type: ExtractionFailureType.failed,
          message: 'Official API returned HTTP ${response.statusCode}.',
          engineName: name,
        );
      }

      final Map<String, dynamic> data = jsonDecode(response.body);
      final title = (data['title'] ?? 'Video').toString().trim();

      // Official public oEmbed APIs provide metadata only and do not
      // expose authorized direct media download streams.
      throw ExtractionException(
        type: ExtractionFailureType.unsupported,
        message:
            'Official API verified "$title", but does not provide direct download URLs.',
        engineName: name,
      );
    } on ExtractionException {
      rethrow;
    } catch (e) {
      throw ExtractionException(
        type: ExtractionFailureType.networkError,
        message: 'Official API request failed: $e',
        engineName: name,
      );
    }
  }

  Uri? _oEmbedEndpoint(PlatformInfo platform) {
    final encoded = Uri.encodeQueryComponent(platform.normalizedUrl);
    switch (platform.platform) {
      case MediaPlatform.youtube:
        return Uri.parse(
          'https://www.youtube.com/oembed?url=$encoded&format=json',
        );
      case MediaPlatform.tiktok:
        return Uri.parse('https://www.tiktok.com/oembed?url=$encoded');
      default:
        return null;
    }
  }
}
