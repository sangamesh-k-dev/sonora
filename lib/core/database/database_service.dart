import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class PlayStat {
  const PlayStat({
    required this.trackId,
    required this.playCount,
    required this.lastPlayedAt,
  });

  final String trackId;
  final int playCount;
  final int lastPlayedAt;
}

class DatabaseService {
  DatabaseService({Database? overrideDb}) : _db = overrideDb;

  Database? _db;
  static const int _schemaVersion = 2;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, 'sonora.db');
    _db = await openDatabase(
      dbPath,
      version: _schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: createSchema,
      onUpgrade: upgradeSchema,
    );
    return _db!;
  }

  static Future<void> createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE imported_tracks (
        id TEXT PRIMARY KEY,
        uri TEXT NOT NULL,
        file_path TEXT NOT NULL,
        title TEXT NOT NULL,
        artist TEXT NOT NULL,
        album TEXT NOT NULL,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        track_number INTEGER,
        date_added INTEGER NOT NULL,
        size_bytes INTEGER,
        format TEXT NOT NULL,
        bitrate INTEGER,
        sample_rate INTEGER,
        lyrics TEXT,
        artwork_path TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE playlists (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE playlist_tracks (
        playlist_id TEXT NOT NULL,
        track_id TEXT NOT NULL,
        position INTEGER NOT NULL,
        added_at INTEGER NOT NULL,
        PRIMARY KEY (playlist_id, track_id),
        FOREIGN KEY (playlist_id) REFERENCES playlists(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE favorites (
        track_id TEXT PRIMARY KEY,
        added_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE play_history (
        track_id TEXT PRIMARY KEY,
        play_count INTEGER NOT NULL DEFAULT 1,
        last_played_at INTEGER NOT NULL
      )
    ''');

    await _createHiddenTracksTable(db);
  }

  static Future<void> upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await _createHiddenTracksTable(db);
    }
  }

  static Future<void> _createHiddenTracksTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS hidden_tracks (
        track_id TEXT PRIMARY KEY,
        hidden_at INTEGER NOT NULL
      )
    ''');
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
