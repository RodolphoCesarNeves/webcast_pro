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
    _db = await openDatabase(path, version: 1, onCreate: (db, _) async {
      await db.execute('CREATE TABLE favorites (id INTEGER PRIMARY KEY AUTOINCREMENT, url TEXT UNIQUE, title TEXT)');
      await db.execute('CREATE TABLE history (id INTEGER PRIMARY KEY AUTOINCREMENT, url TEXT, title TEXT, visited_at TEXT)');
      await db.execute('CREATE TABLE playlist (id INTEGER PRIMARY KEY AUTOINCREMENT, url TEXT, title TEXT, kind TEXT)');
      await db.execute('CREATE TABLE recent_media (id INTEGER PRIMARY KEY AUTOINCREMENT, url TEXT, title TEXT, played_at TEXT)');
    });
    return _db!;
  }

  Future<void> addHistory(String url, String title) async {
    final db = await database;
    await db.insert('history', {'url': url, 'title': title, 'visited_at': DateTime.now().toIso8601String()});
  }

  Future<void> addFavorite(String url, String title) async {
    final db = await database;
    await db.insert('favorites', {'url': url, 'title': title},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, Object?>>> getFavorites() async =>
      (await database).query('favorites', orderBy: 'id DESC');

  Future<void> addToPlaylist(MediaItem item) async {
    final db = await database;
    await db.insert('playlist', {'url': item.url, 'title': item.title, 'kind': item.kind});
  }
}
