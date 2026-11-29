import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:sap_video_downloader/data/models/download_task.dart';
import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/data/services/engine_prefs.dart';
import 'package:sap_video_downloader/data/services/ytdlp_channel.dart';

class DownloadManager extends ChangeNotifier {
  static final _aria2Pct = RegExp(r'\((\d{1,3})%\)');
  static final _aria2Spd = RegExp(r'DL:([^\s\]]+)');
  final List<DownloadTask> _tasks = [];
  final Map<String, http.Client> _httpClients = {};
  StreamSubscription<YtDlpProgressEvent>? _progressSub;

  Future<void> Function(DownloadTask task)? onTaskCompleted;

  DownloadManager({this.onTaskCompleted}) {
    _progressSub = YtDlpChannel.progressStream.listen(_handleYtDlpProgress);
  }

  List<DownloadTask> get tasks => List.unmodifiable(_tasks);

  int get activeCount => _tasks.where((t) => t.isActive).length;

  Future<DownloadTask> enqueue(MediaInfo info, MediaFormat format) async {
    final id = 'dl_${DateTime.now().millisecondsSinceEpoch}';
    final task = DownloadTask(
      id: id,
      title: info.title,
      originalUrl: info.originalUrl,
      thumbnailUrl: info.thumbnailUrl,
      platformName: info.platform.name,
      qualityLabel: format.qualityLabel,
      ext: format.ext,
      isAudioOnly: format.isAudioOnly,
      directUrl: format.directUrl,
      ytDlpFormatSelector: format.ytDlpFormatSelector,
      requiresFfmpeg: format.requiresFfmpeg,
      headers: format.headers,
      totalBytes: format.fileSizeBytes,
      createdAt: DateTime.now(),
    );

    _tasks.insert(0, task);
    notifyListeners();

    unawaited(_startTask(task));
    return task;
  }

  Future<void> _startTask(DownloadTask task) async {
    if (task.supportsPauseResume) {
      await _runDirectHttpDownload(task);
    } else {
      await _runYtDlpDownload(task);
    }
  }

  Future<void> _runDirectHttpDownload(DownloadTask task) async {
    final url = task.directUrl;
    if (url == null || url.isEmpty) {
      await _runYtDlpDownload(task);
      return;
    }

    task.status = DownloadStatus.downloading;
    task.errorMessage = null;
    notifyListeners();

    http.Client? client;
    IOSink? sink;

    try {
      final tempDir = await YtDlpChannel.getTempDir();
      final tempPath = task.tempFilePath ?? '$tempDir/${task.id}.${task.ext}';
      task.tempFilePath = tempPath;

      final file = File(tempPath);
      int existingBytes = await file.exists() ? await file.length() : 0;

      final request = http.Request('GET', Uri.parse(url));
      request.headers.addAll(task.headers);
      if (existingBytes > 0) {
        request.headers['Range'] = 'bytes=$existingBytes-';
      }

      client = http.Client();
      _httpClients[task.id] = client;

      final response = await client.send(request).timeout(
            const Duration(seconds: 25),
          );

      if (response.statusCode == 403 || response.statusCode == 401) {
        client.close();
        _httpClients.remove(task.id);
        client = null;
        await _runYtDlpDownload(task);
        return;
      }
      if (response.statusCode != 200 && response.statusCode != 206) {
        throw HttpException('Server returned HTTP ${response.statusCode}');
      }

      final isResumed = response.statusCode == 206 && existingBytes > 0;
      if (!isResumed) {
        existingBytes = 0;
      }

      final contentLength = response.contentLength;
      if (contentLength != null && contentLength > 0) {
        task.totalBytes = existingBytes + contentLength;
      }

      task.downloadedBytes = existingBytes;
      sink = file.openWrite(
        mode: isResumed ? FileMode.append : FileMode.write,
      );

      var lastNotify = DateTime.now();

      await for (final chunk in response.stream) {
        if (task.status == DownloadStatus.paused ||
            task.status == DownloadStatus.cancelled) {
          break;
        }
        sink.add(chunk);
        task.downloadedBytes += chunk.length;

        if (task.totalBytes != null && task.totalBytes! > 0) {
          task.progress = (task.downloadedBytes / task.totalBytes!)
              .clamp(0.0, 1.0);
        } else {
          task.progress = -1.0;
        }

        final now = DateTime.now();
        if (now.difference(lastNotify).inMilliseconds >= 200) {
          lastNotify = now;
          notifyListeners();
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (task.status == DownloadStatus.paused) {
        notifyListeners();
        return;
      }

      if (task.status == DownloadStatus.cancelled) {
        if (await file.exists()) await file.delete();
        notifyListeners();
        return;
      }

      task.status = DownloadStatus.merging;
      task.progress = 1.0;
      notifyListeners();

      final saved = await YtDlpChannel.saveToPublicStorage(
        sourcePath: tempPath,
        title: task.title,
        ext: task.ext,
        isAudio: task.isAudioOnly,
      );

      task.savedUri = saved.uri;
      task.displayPath = saved.displayPath;
      task.totalBytes = saved.fileSize > 0 ? saved.fileSize : task.totalBytes;
      task.downloadedBytes = task.totalBytes ?? task.downloadedBytes;
      task.status = DownloadStatus.completed;
      task.progress = 1.0;
      notifyListeners();

      if (onTaskCompleted != null) {
        await onTaskCompleted!(task);
      }
    } catch (e) {
      if (task.status == DownloadStatus.paused ||
          task.status == DownloadStatus.cancelled) {
        notifyListeners();
        return;
      }
      task.status = DownloadStatus.failed;
      task.errorMessage = _friendlyError(e);
      notifyListeners();
    } finally {
      await sink?.close();
      client?.close();
      _httpClients.remove(task.id);
    }
  }

  Future<void> _runYtDlpDownload(DownloadTask task) async {
    task.status = DownloadStatus.downloading;
    task.progress = -1.0;
    task.statusDetail = 'Connecting to source...';
    task.errorMessage = null;
    notifyListeners();

    try {
      final useAria2c = await EnginePrefs.getUseAria2c();
      final saved = await YtDlpChannel.downloadMedia(
        url: task.originalUrl,
        formatSelector: task.ytDlpFormatSelector ?? '',
        title: task.title,
        ext: task.ext,
        isAudioOnly: task.isAudioOnly,
        useAria2c: useAria2c,
        processId: task.id,
      );

      if (task.status == DownloadStatus.cancelled) {
        await YtDlpChannel.deleteFile(saved.uri);
        notifyListeners();
        return;
      }

      task.savedUri = saved.uri;
      task.displayPath = saved.displayPath;
      task.totalBytes = saved.fileSize > 0 ? saved.fileSize : task.totalBytes;
      task.downloadedBytes = saved.fileSize;
      task.status = DownloadStatus.completed;
      task.progress = 1.0;
      task.etaSeconds = 0;
      notifyListeners();

      if (onTaskCompleted != null) {
        await onTaskCompleted!(task);
      }
    } catch (e) {
      if (task.status == DownloadStatus.cancelled) {
        notifyListeners();
        return;
      }
      task.status = DownloadStatus.failed;
      task.errorMessage = _friendlyError(e);
      notifyListeners();
    }
  }

  void _handleYtDlpProgress(YtDlpProgressEvent event) {
    final idx = _tasks.indexWhere((t) => t.id == event.processId);
    if (idx == -1) return;
    final task = _tasks[idx];
    if (!task.isActive) return;

    final lowerLine = event.line.toLowerCase();
    if (lowerLine.contains('[merger]') ||
        lowerLine.contains('[extractaudio]') ||
        lowerLine.contains('merging formats')) {
      task.status = DownloadStatus.merging;
      task.statusDetail = 'Merging audio & video...';
    } else if (event.progressPercent > 0) {
      task.status = DownloadStatus.downloading;
      task.progress = (event.progressPercent / 100.0).clamp(0.0, 1.0);
      task.statusDetail = null;
      if (task.totalBytes != null && task.totalBytes! > 0) {
        task.downloadedBytes = (task.totalBytes! * task.progress).round();
      }
    } else if (event.line.trim().isNotEmpty) {
      final clean = event.line.trim();
      final m = _aria2Pct.firstMatch(clean);
      if (m != null) {
        task.status = DownloadStatus.downloading;
        task.progress = ((int.tryParse(m.group(1) ?? '') ?? 0) / 100.0).clamp(0.0, 1.0);
        if (task.totalBytes != null && task.totalBytes! > 0) {
          task.downloadedBytes = (task.totalBytes! * task.progress).round();
        }
        final spd = _aria2Spd.firstMatch(clean)?.group(1);
        task.statusDetail = spd != null ? 'aria2c • $spd/s' : null;
      } else {
        task.statusDetail = clean.length > 48 ? '${clean.substring(0, 48)}...' : clean;
      }
    }

    if (event.etaSeconds >= 0) {
      task.etaSeconds = event.etaSeconds;
    }
    notifyListeners();
  }

  Future<void> pause(String taskId) async {
    final task = _find(taskId);
    if (task == null || !task.supportsPauseResume) return;
    if (task.status != DownloadStatus.downloading) return;

    task.status = DownloadStatus.paused;
    _httpClients.remove(taskId)?.close();
    notifyListeners();
  }

  Future<void> resume(String taskId) async {
    final task = _find(taskId);
    if (task == null) return;
    if (task.status != DownloadStatus.paused &&
        task.status != DownloadStatus.failed) {
      return;
    }
    unawaited(_startTask(task));
  }

  Future<void> cancel(String taskId) async {
    final task = _find(taskId);
    if (task == null) return;

    task.status = DownloadStatus.cancelled;
    _httpClients.remove(taskId)?.close();
    await YtDlpChannel.cancelProcess(taskId);

    if (task.tempFilePath != null) {
      final f = File(task.tempFilePath!);
      if (await f.exists()) {
        await f.delete();
      }
    }
    notifyListeners();
  }

  void removeTask(String taskId) {
    _tasks.removeWhere((t) => t.id == taskId);
    notifyListeners();
  }

  void clearFinished() {
    _tasks.removeWhere(
      (t) =>
          t.status == DownloadStatus.completed ||
          t.status == DownloadStatus.cancelled ||
          t.status == DownloadStatus.failed,
    );
    notifyListeners();
  }

  DownloadTask? _find(String id) {
    for (final t in _tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  String _friendlyError(Object e) {
    final msg = e.toString();
    if (msg.contains('SocketException') || msg.contains('TimeoutException')) {
      return 'Network interrupted. Tap retry when back online.';
    }
    return msg
        .replaceFirst('HttpException: ', '')
        .replaceFirst('Exception: ', '')
        .split('\n')
        .last
        .trim();
  }

  @override
  void dispose() {
    _progressSub?.cancel();
    for (final client in _httpClients.values) {
      client.close();
    }
    _httpClients.clear();
    super.dispose();
  }
}
