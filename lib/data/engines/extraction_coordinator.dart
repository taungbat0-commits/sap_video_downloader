import 'package:sap_video_downloader/data/engines/tikwm_engine.dart';
import 'package:sap_video_downloader/data/engines/direct_media_engine.dart';
import 'package:sap_video_downloader/data/engines/extraction_engine.dart';
import 'package:sap_video_downloader/data/engines/hls_dash_engine.dart';
import 'package:sap_video_downloader/data/engines/official_api_engine.dart';
import 'package:sap_video_downloader/data/engines/ytdlp_engine.dart';
import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/data/models/platform_info.dart';

class ExtractionCoordinator {
  final List<ExtractionEngine> _engines;

  ExtractionCoordinator({List<ExtractionEngine>? engines})
      : _engines = engines ??
            [
              TikWmEngine(),
              YtDlpEngine(),
              OfficialApiEngine(),
              DirectMediaEngine(),
              HlsDashEngine(),
            ];

  Future<MediaInfo> extract(PlatformInfo platform) async {
    if (!platform.isSupported) {
      throw const ExtractionException(
        type: ExtractionFailureType.unsupported,
        message: 'Please provide a valid http:// or https:// media link.',
        engineName: 'Coordinator',
      );
    }

    final compatible = _engines.where((e) => e.supports(platform)).toList();
    if (compatible.isEmpty) {
      throw ExtractionException(
        type: ExtractionFailureType.unsupported,
        message: 'No compatible extraction engine found for ${platform.name}.',
        engineName: 'Coordinator',
      );
    }

    final List<ExtractionException> errors = [];

    for (final engine in compatible) {
      try {
        final info = await engine.extract(platform);
        if (info.formats.isNotEmpty) {
          return info;
        }
      } on ExtractionException catch (e) {
        if (e.blocksFallback) {
          rethrow;
        }
        errors.add(e);
      } catch (e) {
        errors.add(
          ExtractionException(
            type: ExtractionFailureType.failed,
            message: e.toString(),
            engineName: engine.name,
          ),
        );
      }
    }

    final summary = errors.isNotEmpty
        ? errors.first.message
        : 'Unable to extract downloadable media from this link.';

    throw ExtractionException(
      type: ExtractionFailureType.failed,
      message: summary,
      engineName: 'Coordinator',
    );
  }
}
