import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../domain/media_item.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final path = p.join(await getDatabasesPath(), 'webcast_pro.db');
    _db = await openDatabase(path, version: 2, onCreate: (db, _) async {
      await db.execute('CREATE TABLE favorites (id INTEGER PRIMARY KEY AUTOINCREMENT, url TEXT UNIQUE, title TEXT)');
      await db.execute('CREATE TABLE history (id INTEGER PRIMARY KEY AUTOINCREMENT, url TEXT, title TEXT, visited_at TEXT)');
      await db.execute('CREATE TABLE playlist (id INTEGER PRIMARY KEY AUTOINCREMENT, url TEXT UNIQUE, title TEXT, kind TEXT)');
      await db.execute('CREATE TABLE recent_media (id INTEGER PRIMARY KEY AUTOINCREMENT, url TEXT UNIQUE, title TEXT, played_at TEXT)');
    }, onUpgrade: (db, oldVersion, newVersion) async {
      if (oldVersion < 2) {
        await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_playlist_url ON playlist(url)');
        await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_recent_media_url ON recent_media(url)');
      }
    });
    return _db!;
  }

  Future<void> addHistory(String url, String title) async {
    final db = await database;
    await db.insert('history', {'url': url, 'title': title, 'visited_at': DateTime.now().toIso8601String()});
  }

  Future<List<Map<String, Object?>>> getHistory() async =>
      (await database).query('history', orderBy: 'id DESC', limit: 300);

  Future<void> clearHistory() async => (await database).delete('history');

  Future<void> addFavorite(String url, String title) async {
    final db = await database;
    await db.insert('favorites', {'url': url, 'title': title},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> removeFavorite(String url) async =>
      (await database).delete('favorites', where: 'url = ?', whereArgs: [url]);

  Future<bool> isFavorite(String url) async =>
      (await database).query('favorites', where: 'url = ?', whereArgs: [url], limit: 1).then((rows) => rows.isNotEmpty);

  Future<List<Map<String, Object?>>> getFavorites() async =>
      (await database).query('favorites', orderBy: 'id DESC');

  Future<void> addToPlaylist(MediaItem item) async {
    final db = await database;
    await db.insert('playlist', {'url': item.url, 'title': item.title, 'kind': item.kind},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, Object?>>> getPlaylist() async =>
      (await database).query('playlist', orderBy: 'id DESC');

  Future<void> removeFromPlaylist(String url) async =>
      (await database).delete('playlist', where: 'url = ?', whereArgs: [url]);

  Future<void> addRecentMedia(MediaItem item) async {
    final db = await database;
    await db.insert('recent_media', {
      'url': item.url, 'title': item.title, 'played_at': DateTime.now().toIso8601String()
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, Object?>>> getRecentMedia() async =>
      (await database).query('recent_media', orderBy: 'played_at DESC', limit: 100);
}
