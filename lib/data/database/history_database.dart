import 'package:path/path.dart' as p;
import 'package:sap_video_downloader/data/models/download_history_item.dart';
import 'package:sqflite/sqflite.dart';

class HistoryDatabase {
  HistoryDatabase._();
  static final HistoryDatabase instance = HistoryDatabase._();

  static const _dbName = 'sap_downloader_history.db';
  static const _table = 'download_history';
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _dbName);
    _db = await openDatabase(
      fullPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_table (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            original_url TEXT NOT NULL,
            thumbnail_url TEXT,
            platform_name TEXT NOT NULL,
            quality_label TEXT NOT NULL,
            ext TEXT NOT NULL,
            is_audio_only INTEGER NOT NULL DEFAULT 0,
            file_size_bytes INTEGER NOT NULL DEFAULT 0,
            saved_uri TEXT NOT NULL,
            display_path TEXT NOT NULL,
            downloaded_at INTEGER NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  Future<int> insert(DownloadHistoryItem item) async {
    final db = await database;
    return db.insert(_table, item.toMap());
  }

  Future<List<DownloadHistoryItem>> getAll() async {
    final db = await database;
    final rows = await db.query(_table, orderBy: 'downloaded_at DESC');
    return rows.map(DownloadHistoryItem.fromMap).toList();
  }

  Future<int> deleteById(int id) async {
    final db = await database;
    return db.delete(_table, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> clearAll() async {
    final db = await database;
    return db.delete(_table);
  }
}
