import 'package:flutter/services.dart';

class EngineStatus {
  final bool initialized;
  final bool ffmpegReady;
  final String version;
  final String? error;

  const EngineStatus({
    required this.initialized,
    required this.ffmpegReady,
    required this.version,
    this.error,
  });
}

class YtDlpChannel {
  static const MethodChannel _channel = MethodChannel('com.ngashein.dl/ytdlp');

  static Future<EngineStatus> initEngine() async {
    try {
      final result = await _channel.invokeMethod>(
        'initEngine',
      );
      if (result == null) {
        return const EngineStatus(
          initialized: false,
          ffmpegReady: false,
          version: '',
          error: 'Empty response from native engine',
        );
      }
      return EngineStatus(
        initialized: result['initialized'] == true,
        ffmpegReady: result['ffmpegReady'] == true,
        version: (result['version'] ?? '').toString(),
      );
    } on PlatformException catch (e) {
      return EngineStatus(
        initialized: false,
        ffmpegReady: false,
        version: '',
        error: e.message ?? e.code,
      );
    }
  }

  static Future<String> extractInfoJson(
    String url, {
    String processId = 'extract_info',
  }) async {
    final jsonText = await _channel.invokeMethod<String>('extractInfo', {
      'url': url,
      'processId': processId,
    });
    if (jsonText == null || jsonText.trim().isEmpty) {
      throw PlatformException(
        code: 'EMPTY_OUTPUT',
        message: 'No metadata returned by yt-dlp',
      );
    }
    return jsonText;
  }

  static Future<bool> cancelProcess(String processId) async {
    final result = await _channel.invokeMethod<bool>('cancelProcess', {
      'processId': processId,
    });
    return result ?? false;
  }
}
