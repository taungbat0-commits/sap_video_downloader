import 'package:flutter/services.dart';
import 'package:sap_video_downloader/data/models/download_task.dart';

class EngineStatus {
  final bool initialized;
  final bool ffmpegReady;
  final bool aria2cReady;
  final String version;
  final String? error;

  const EngineStatus({
    required this.initialized,
    required this.ffmpegReady,
    this.aria2cReady = false,
    required this.version,
    this.error,
  });
}

class YtDlpUpdateResult {
  final String status;
  final String version;
  final String channel;
  final String? error;

  const YtDlpUpdateResult({
    required this.status,
    required this.version,
    required this.channel,
    this.error,
  });

  bool get isUpdated => status == 'DONE';
  bool get isAlreadyLatest => status == 'ALREADY_UP_TO_DATE';
  bool get isSuccess => isUpdated || isAlreadyLatest;
}

class YtDlpProgressEvent {
  final String processId;
  final double progressPercent;
  final int etaSeconds;
  final String line;

  const YtDlpProgressEvent({
    required this.processId,
    required this.progressPercent,
    required this.etaSeconds,
    required this.line,
  });
}

class YtDlpChannel {
  static const MethodChannel _channel = MethodChannel('com.ngashein.dl/ytdlp');
  static const EventChannel _progressChannel = EventChannel(
    'com.ngashein.dl/ytdlp_progress',
  );

  static Stream<YtDlpProgressEvent>? _progressStream;

  static Stream<YtDlpProgressEvent> get progressStream {
    _progressStream ??= _progressChannel.receiveBroadcastStream().map((event) {
      final map = event is Map ? event : const {};
      return YtDlpProgressEvent(
        processId: (map['processId'] ?? '').toString(),
        progressPercent: (map['progress'] as num?)?.toDouble() ?? -1.0,
        etaSeconds: (map['eta'] as num?)?.toInt() ?? -1,
        line: (map['line'] ?? '').toString(),
      );
    });
    return _progressStream!;
  }

  static Future<EngineStatus> initEngine() async {
    try {
      final dynamic raw = await _channel.invokeMethod('initEngine');
      if (raw is! Map) {
        return const EngineStatus(
          initialized: false,
          ffmpegReady: false,
          version: '',
          error: 'Empty response from native engine',
        );
      }
      return EngineStatus(
        initialized: raw['initialized'] == true,
        ffmpegReady: raw['ffmpegReady'] == true,
        aria2cReady: raw['aria2cReady'] == true,
        version: (raw['version'] ?? '').toString(),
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

  static Future<YtDlpUpdateResult> updateYtDlp({String channel = 'nightly'}) async {
    try {
      final dynamic raw = await _channel.invokeMethod('updateYtDlp', {'channel': channel});
      if (raw is! Map) {
        return YtDlpUpdateResult(status: 'FAILED', version: '', channel: channel, error: 'Empty response');
      }
      return YtDlpUpdateResult(
        status: (raw['status'] ?? 'FAILED').toString(),
        version: (raw['version'] ?? '').toString(),
        channel: (raw['channel'] ?? channel).toString(),
      );
    } on PlatformException catch (e) {
      return YtDlpUpdateResult(status: 'FAILED', version: '', channel: channel, error: e.message ?? e.code);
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

  static Future<SavedFileResult> downloadMedia({
    required String url,
    required String formatSelector,
    required String title,
    required String ext,
    required bool isAudioOnly,
    required String processId,
    bool useAria2c = true,
  }) async {
    final dynamic raw = await _channel.invokeMethod(
      'downloadMedia',
      {
        'url': url,
        'formatSelector': formatSelector,
        'title': title,
        'ext': ext,
        'isAudioOnly': isAudioOnly,
        'useAria2c': useAria2c,
        'processId': processId,
      },
    );
    if (raw is! Map) {
      throw PlatformException(
        code: 'EMPTY_RESULT',
        message: 'Native download returned empty result',
      );
    }
    return SavedFileResult.fromMap(raw);
  }

  static Future<SavedFileResult> saveToPublicStorage({
    required String sourcePath,
    required String title,
    required String ext,
    required bool isAudio,
  }) async {
    final dynamic raw = await _channel.invokeMethod(
      'saveToPublicStorage',
      {
        'sourcePath': sourcePath,
        'title': title,
        'ext': ext,
        'isAudio': isAudio,
      },
    );
    if (raw is! Map) {
      throw PlatformException(
        code: 'SAVE_FAILED',
        message: 'Failed to save file to public storage',
      );
    }
    return SavedFileResult.fromMap(raw);
  }

  static Future<int> getAndroidSdkInt() async {
    try {
      final sdk = await _channel.invokeMethod<int>('getSdkInt');
      return sdk ?? 29;
    } catch (_) {
      return 29;
    }
  }

  static Future<String> getTempDir() async {
    final dir = await _channel.invokeMethod<String>('getTempDir');
    if (dir == null || dir.isEmpty) {
      throw PlatformException(
        code: 'TEMP_DIR_FAILED',
        message: 'Could not resolve temporary download directory',
      );
    }
    return dir;
  }

  static Future<bool> openFile(String uri, String ext) async {
    final ok = await _channel.invokeMethod<bool>('openFile', {
      'uri': uri,
      'ext': ext,
    });
    return ok ?? false;
  }

  static Future<bool> shareFile(String uri, String ext, String title) async {
    final ok = await _channel.invokeMethod<bool>('shareFile', {
      'uri': uri,
      'ext': ext,
      'title': title,
    });
    return ok ?? false;
  }

  static Future<bool> deleteFile(String uri) async {
    final ok = await _channel.invokeMethod<bool>('deleteFile', {'uri': uri});
    return ok ?? false;
  }

  static Future<bool> cancelProcess(String processId) async {
    final result = await _channel.invokeMethod<bool>('cancelProcess', {
      'processId': processId,
    });
    return result ?? false;
  }
}
