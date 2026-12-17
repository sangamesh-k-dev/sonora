import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/database/database_service.dart';
import '../library/track_model.dart';
import 'playlist_model.dart';

class PlaylistRepository {
  PlaylistRepository(this._dbService);

  final DatabaseService _dbService;
  static const _uuid = Uuid();

  Future<List<Playlist>> getAllPlaylists() async {
    final db = await _dbService.database;
    final rows = await db.query('playlists', orderBy: 'updated_at DESC');
    final playlists = <Playlist>[];
    for (final row in rows) {
      final id = row['id']! as String;
      final trackRows = await db.query(
        'playlist_tracks',
        columns: ['track_id'],
        where: 'playlist_id = ?',
        whereArgs: [id],
        orderBy: 'position ASC',
      );
      playlists.add(
        Playlist(
          id: id,
          name: row['name']! as String,
          trackIds: trackRows.map((r) => r['track_id']! as String).toList(),
          createdAt: row['created_at']! as int,
          updatedAt: row['updated_at']! as int,
        ),
      );
    }
    return playlists;
  }

  Future<Playlist> createPlaylist(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Playlist name cannot be empty');
    }
    final db = await _dbService.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = _uuid.v4();
    await db.insert('playlists', {
      'id': id,
      'name': trimmed,
      'created_at': now,
      'updated_at': now,
    });
    return Playlist(
      id: id,
      name: trimmed,
      trackIds: const [],
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<void> renamePlaylist(String playlistId, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final db = await _dbService.database;
    await db.update(
      'playlists',
      {
        'name': trimmed,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [playlistId],
    );
  }

  Future<void> deletePlaylist(String playlistId) async {
    final db = await _dbService.database;
    await db.delete('playlists', where: 'id = ?', whereArgs: [playlistId]);
  }

  Future<void> addTrackToPlaylist(String playlistId, String trackId) async {
    final db = await _dbService.database;
    final existing = await db.query(
      'playlist_tracks',
      where: 'playlist_id = ? AND track_id = ?',
      whereArgs: [playlistId, trackId],
    );
    if (existing.isNotEmpty) return;

    final maxPosResult = await db.rawQuery(
      'SELECT MAX(position) as max_pos FROM playlist_tracks WHERE playlist_id = ?',
      [playlistId],
    );
    final maxPos = (maxPosResult.first['max_pos'] as int?) ?? -1;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.insert('playlist_tracks', {
      'playlist_id': playlistId,
      'track_id': trackId,
      'position': maxPos + 1,
      'added_at': now,
    });
    await db.update(
      'playlists',
      {'updated_at': now},
      where: 'id = ?',
      whereArgs: [playlistId],
    );
  }

  Future<void> removeTrackFromPlaylist(
    String playlistId,
    String trackId,
  ) async {
    final db = await _dbService.database;
    await db.delete(
      'playlist_tracks',
      where: 'playlist_id = ? AND track_id = ?',
      whereArgs: [playlistId, trackId],
    );
    await db.update(
      'playlists',
      {'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [playlistId],
    );
  }

  Future<void> reorderPlaylistTracks(
    String playlistId,
    List<String> orderedTrackIds,
  ) async {
    final db = await _dbService.database;
    await db.transaction((txn) async {
      for (var i = 0; i < orderedTrackIds.length; i++) {
        await txn.update(
          'playlist_tracks',
          {'position': i},
          where: 'playlist_id = ? AND track_id = ?',
          whereArgs: [playlistId, orderedTrackIds[i]],
        );
      }
      await txn.update(
        'playlists',
        {'updated_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [playlistId],
      );
    });
  }

  Future<Set<String>> getFavoriteIds() async {
    final db = await _dbService.database;
    final rows = await db.query('favorites', columns: ['track_id']);
    return rows.map((r) => r['track_id']! as String).toSet();
  }

  Future<bool> toggleFavorite(String trackId) async {
    final db = await _dbService.database;
    final existing = await db.query(
      'favorites',
      where: 'track_id = ?',
      whereArgs: [trackId],
    );
    if (existing.isNotEmpty) {
      await db.delete(
        'favorites',
        where: 'track_id = ?',
        whereArgs: [trackId],
      );
      return false;
    }
    await db.insert('favorites', {
      'track_id': trackId,
      'added_at': DateTime.now().millisecondsSinceEpoch,
    });
    return true;
  }

  Future<void> recordPlay(String trackId) async {
    final db = await _dbService.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.rawInsert(
      '''
      INSERT INTO play_history (track_id, play_count, last_played_at)
      VALUES (?, 1, ?)
      ON CONFLICT(track_id) DO UPDATE SET
        play_count = play_count + 1,
        last_played_at = excluded.last_played_at
      ''',
      [trackId, now],
    );
  }

  Future<List<PlayStat>> getPlayStats() async {
    final db = await _dbService.database;
    final rows = await db.query(
      'play_history',
      orderBy: 'last_played_at DESC',
    );
    return rows
        .map(
          (r) => PlayStat(
            trackId: r['track_id']! as String,
            playCount: r['play_count']! as int,
            lastPlayedAt: r['last_played_at']! as int,
          ),
        )
        .toList();
  }

  Future<List<Track>> getImportedTracks() async {
    final db = await _dbService.database;
    final rows = await db.query(
      'imported_tracks',
      orderBy: 'date_added DESC',
    );
    return rows.map(Track.fromDbMap).toList();
  }

  Future<void> upsertImportedTrack(Track track) async {
    final db = await _dbService.database;
    await db.insert(
      'imported_tracks',
      track.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteImportedTrack(String trackId) async {
    final db = await _dbService.database;
    await db.delete('imported_tracks', where: 'id = ?', whereArgs: [trackId]);
  }

  Future<Set<String>> getHiddenTrackIds() async {
    final db = await _dbService.database;
    final rows = await db.query('hidden_tracks', columns: ['track_id']);
    return rows.map((r) => r['track_id']! as String).toSet();
  }

  Future<void> hideTracks(Iterable<String> trackIds) async {
    final db = await _dbService.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      for (final id in trackIds) {
        await txn.insert(
          'hidden_tracks',
          {'track_id': id, 'hidden_at': now},
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        await txn.delete(
          'playlist_tracks',
          where: 'track_id = ?',
          whereArgs: [id],
        );
        await txn.delete(
          'favorites',
          where: 'track_id = ?',
          whereArgs: [id],
        );
      }
    });
  }

  Future<void> clearHiddenTracks() async {
    final db = await _dbService.database;
    await db.delete('hidden_tracks');
  }

  Future<void> removeTracksFromPlaylist(
    String playlistId,
    Iterable<String> trackIds,
  ) async {
    final db = await _dbService.database;
    await db.transaction((txn) async {
      for (final trackId in trackIds) {
        await txn.delete(
          'playlist_tracks',
          where: 'playlist_id = ? AND track_id = ?',
          whereArgs: [playlistId, trackId],
        );
      }
      await txn.update(
        'playlists',
        {'updated_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [playlistId],
      );
    });
  }

  Future<void> addTracksToPlaylist(
    String playlistId,
    Iterable<String> trackIds,
  ) async {
    for (final trackId in trackIds) {
      await addTrackToPlaylist(playlistId, trackId);
    }
  }
}
