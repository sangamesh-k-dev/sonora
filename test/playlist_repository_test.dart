import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/database/database_service.dart';
import 'package:sonora/features/library/track_model.dart';
import 'package:sonora/features/playlists/playlist_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  late PlaylistRepository repo;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
        onCreate: DatabaseService.createSchema,
      ),
    );
    repo = PlaylistRepository(DatabaseService(overrideDb: db));
  });

  tearDown(() async {
    await db.close();
  });

  test('create, rename, add, reorder, remove, and delete playlist', () async {
    final created = await repo.createPlaylist('Road Trip');
    expect(created.name, 'Road Trip');

    await repo.addTrackToPlaylist(created.id, 't1');
    await repo.addTrackToPlaylist(created.id, 't2');
    await repo.addTrackToPlaylist(created.id, 't2'); // duplicate ignored

    var all = await repo.getAllPlaylists();
    expect(all.length, 1);
    expect(all.first.trackIds, ['t1', 't2']);

    await repo.reorderPlaylistTracks(created.id, ['t2', 't1']);
    all = await repo.getAllPlaylists();
    expect(all.first.trackIds, ['t2', 't1']);

    await repo.renamePlaylist(created.id, 'Night Drive');
    await repo.removeTrackFromPlaylist(created.id, 't1');
    all = await repo.getAllPlaylists();
    expect(all.first.name, 'Night Drive');
    expect(all.first.trackIds, ['t2']);

    await repo.deletePlaylist(created.id);
    all = await repo.getAllPlaylists();
    expect(all, isEmpty);
  });

  test('favorites and play history persist accurately', () async {
    expect(await repo.toggleFavorite('track_1'), isTrue);
    expect(await repo.getFavoriteIds(), {'track_1'});
    expect(await repo.toggleFavorite('track_1'), isFalse);
    expect(await repo.getFavoriteIds(), isEmpty);

    await repo.recordPlay('track_1');
    await repo.recordPlay('track_1');
    await repo.recordPlay('track_2');

    final stats = await repo.getPlayStats();
    final t1 = stats.firstWhere((s) => s.trackId == 'track_1');
    final t2 = stats.firstWhere((s) => s.trackId == 'track_2');
    expect(t1.playCount, 2);
    expect(t2.playCount, 1);
  });

  test('imported tracks round-trip through SQLite', () async {
    const track = Track(
      id: 'imp_abc',
      uri: 'file:///music/demo.flac',
      filePath: '/music/demo.flac',
      title: 'Lossless Demo',
      artist: 'Sonora Band',
      album: 'Test Session',
      duration: Duration(minutes: 4, seconds: 12),
      format: 'FLAC',
      bitrate: 1024,
      sampleRate: 44100,
      isImported: true,
    );

    await repo.upsertImportedTrack(track);
    final loaded = await repo.getImportedTracks();
    expect(loaded.length, 1);
    expect(loaded.first.title, 'Lossless Demo');
    expect(loaded.first.format, 'FLAC');
    expect(loaded.first.bitrate, 1024);
  });

  test('batch add, batch remove, and hide/restore tracks work in SQLite', () async {
    final pl = await repo.createPlaylist('Mix');
    await repo.addTracksToPlaylist(pl.id, ['t1', 't2', 't3']);
    var playlists = await repo.getAllPlaylists();
    expect(playlists.first.trackIds, ['t1', 't2', 't3']);

    await repo.removeTracksFromPlaylist(pl.id, ['t1', 't3']);
    playlists = await repo.getAllPlaylists();
    expect(playlists.first.trackIds, ['t2']);

    await repo.toggleFavorite('t2');
    await repo.hideTracks(['t2', 't3']);
    expect(await repo.getHiddenTrackIds(), {'t2', 't3'});
    expect(await repo.getFavoriteIds(), isEmpty);
    playlists = await repo.getAllPlaylists();
    expect(playlists.first.trackIds, isEmpty);

    await repo.clearHiddenTracks();
    expect(await repo.getHiddenTrackIds(), isEmpty);
  });
}
