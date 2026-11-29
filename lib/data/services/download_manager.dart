import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:sap_video_downloader/data/models/download_task.dart';
import 'package:sap_video_downloader/data/models/media_info.dart';
import 'package:sap_video_downloader/data/services/ytdlp_channel.dart';

class DownloadManager extends ChangeNotifier {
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

  Future<void> _cleanupPartFiles(String? tempPath) async {
    if (tempPath == null) return;
    for (var i = 0; i < 4; i++) {
      final pf = File('$tempPath.part$i');
      if (await pf.exists()) {
        try {
          await pf.delete();
        } catch (_) {}
      }
    }
  }

  Future<bool> _tryMultiPartDownload(
    DownloadTask task,
    String url,
    String tempPath,
    http.Client client,
  ) async {
    const parts = 4;
    const minMultiPartBytes = 2 * 1024 * 1024; // 2 MB

    final probeClient = http.Client();
    int? totalSize;
    try {
      final probeReq = http.Request('GET', Uri.parse(url));
      probeReq.headers.addAll(task.headers);
      probeReq.headers['Range'] = 'bytes=0-0';

      final probeRes = await probeClient.send(probeReq).timeout(
            const Duration(seconds: 12),
          );
      if (probeRes.statusCode != 206) {
        return false;
      }
      final cr = probeRes.headers['content-range'] ?? '';
      final m = RegExp(r'/(\d+)$').firstMatch(cr);
      totalSize = m != null ? int.tryParse(m.group(1)!) : null;
    } finally {
      probeClient.close();
    }

    if (totalSize == null || totalSize < minMultiPartBytes) {
      return false;
    }

    final size = totalSize;
    task.totalBytes = size;
    final chunkSize = (size / parts).ceil();
    final partFiles = List.generate(parts, (i) => File('$tempPath.part$i'));
    final partDone = List<int>.filled(parts, 0);
    var lastNotify = DateTime.now();

    Future<void> downloadPart(int i) async {
      final start = i * chunkSize;
      final end = i == parts - 1 ? size - 1 : ((i + 1) * chunkSize - 1);
      final expectedLen = end - start + 1;
      final pFile = partFiles[i];

      var existing = await pFile.exists() ? await pFile.length() : 0;
      if (existing > expectedLen) {
        await pFile.delete();
        existing = 0;
      }
      partDone[i] = existing;
      if (existing == expectedLen) return;

      final req = http.Request('GET', Uri.parse(url));
      req.headers.addAll(task.headers);
      req.headers['Range'] = 'bytes=${start + existing}-$end';

      final res = await client.send(req).timeout(const Duration(seconds: 25));
      if (res.statusCode != 206) {
        throw HttpException('Part $i returned HTTP ${res.statusCode}');
      }

      final sink = pFile.openWrite(
        mode: existing > 0 ? FileMode.append : FileMode.write,
      );
      try {
        await for (final chunk in res.stream) {
          if (task.status == DownloadStatus.paused ||
              task.status == DownloadStatus.cancelled) {
            break;
          }
          sink.add(chunk);
          partDone[i] += chunk.length;
          task.downloadedBytes = partDone.fold(0, (a, b) => a + b);
          task.progress = (task.downloadedBytes / size).clamp(0.0, 1.0);

          final now = DateTime.now();
          if (now.difference(lastNotify).inMilliseconds >= 200) {
            lastNotify = now;
            notifyListeners();
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
    }

    await Future.wait(List.generate(parts, downloadPart));

    if (task.status == DownloadStatus.paused ||
        task.status == DownloadStatus.cancelled) {
      return true;
    }

    final outFile = File(tempPath);
    final outSink = outFile.openWrite(mode: FileMode.write);
    try {
      for (final pf in partFiles) {
        await outSink.addStream(pf.openRead());
      }
      await outSink.flush();
    } finally {
      await outSink.close();
    }
    await _cleanupPartFiles(tempPath);
    return true;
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

      client = http.Client();
      _httpClients[task.id] = client;

      var usedMultiPart = false;
      if (existingBytes == 0) {
        try {
          usedMultiPart = await _tryMultiPartDownload(
            task,
            url,
            tempPath,
            client,
          );
        } catch (_) {
          if (task.status == DownloadStatus.paused ||
              task.status == DownloadStatus.cancelled) {
            rethrow;
          }
          await _cleanupPartFiles(tempPath);
          usedMultiPart = false;
        }
      }

      if (usedMultiPart) {
        if (task.status == DownloadStatus.paused) {
          notifyListeners();
          return;
        }
        if (task.status == DownloadStatus.cancelled) {
          await _cleanupPartFiles(tempPath);
          if (await file.exists()) await file.delete();
          notifyListeners();
          return;
        }
      } else {
        final request = http.Request('GET', Uri.parse(url));
        request.headers.addAll(task.headers);
        if (existingBytes > 0) {
          request.headers['Range'] = 'bytes=$existingBytes-';
        }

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
      if (task.status == DownloadStatus.cancelled) {
        await _cleanupPartFiles(task.tempFilePath);
        if (task.tempFilePath != null) {
          final f = File(task.tempFilePath!);
          if (await f.exists()) await f.delete();
        }
        notifyListeners();
        return;
      }
      if (task.status == DownloadStatus.paused) {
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
      final saved = await YtDlpChannel.downloadMedia(
        url: task.originalUrl,
        formatSelector: task.ytDlpFormatSelector ?? '',
        title: task.title,
        ext: task.ext,
        isAudioOnly: task.isAudioOnly,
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
      task.statusDetail = clean.length > 48 ? '${clean.substring(0, 48)}...' : clean;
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
    final cleaned = msg
        .replaceFirst(RegExp(r'^PlatformException\([^,]+,\s*'), '')
        .replaceFirst(RegExp(r',\s*null,\s*null\)\s*$'), '')
        .replaceFirst('HttpException: ', '')
        .replaceFirst('Exception: ', '');
    final lines = cleaned.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    return lines.isEmpty ? 'Download failed' : lines.last;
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
