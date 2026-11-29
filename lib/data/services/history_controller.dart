import 'package:flutter/foundation.dart';
import 'package:sap_video_downloader/data/database/history_database.dart';
import 'package:sap_video_downloader/data/models/download_history_item.dart';
import 'package:sap_video_downloader/data/models/download_task.dart';
import 'package:sap_video_downloader/data/services/ytdlp_channel.dart';

class HistoryController extends ChangeNotifier {
  final HistoryDatabase _db = HistoryDatabase.instance;
  List<DownloadHistoryItem> _items = [];
  bool _isLoading = false;

  List<DownloadHistoryItem> get items => List.unmodifiable(_items);
  bool get isLoading => _isLoading;

  Future<void> load() async {
    _isLoading = true;
    notifyListeners();
    try {
      _items = await _db.getAll();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> addFromTask(DownloadTask task) async {
    final item = DownloadHistoryItem.fromTask(task);
    await _db.insert(item);
    _items = await _db.getAll();
    notifyListeners();
  }

  Future<void> deleteItem(
    DownloadHistoryItem item, {
    bool deleteFileOnDevice = false,
  }) async {
    if (deleteFileOnDevice && item.savedUri.isNotEmpty) {
      await YtDlpChannel.deleteFile(item.savedUri);
    }
    if (item.id != null) {
      await _db.deleteById(item.id!);
    }
    _items.removeWhere((e) => e.id == item.id);
    notifyListeners();
  }

  Future<void> clearHistory() async {
    await _db.clearAll();
    _items = [];
    notifyListeners();
  }
}
