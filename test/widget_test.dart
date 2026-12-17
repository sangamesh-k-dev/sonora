import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sonora/app.dart';
import 'package:sonora/core/database/database_service.dart';
import 'package:sonora/core/permissions/media_permission_service.dart';
import 'package:sonora/features/library/library_provider.dart';
import 'package:sonora/features/library/library_repository.dart';
import 'package:sonora/features/library/track_model.dart';
import 'package:sonora/features/player/audio_handler.dart';
import 'package:sonora/features/player/player_provider.dart';
import 'package:sonora/features/playlists/playlist_model.dart';
import 'package:sonora/features/playlists/playlist_repository.dart';
import 'package:sonora/features/settings/settings_provider.dart';

class _FakePermissionService extends MediaPermissionService {
  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<bool> requestPermission() async => true;
}

class _FakePlaylistRepository extends PlaylistRepository {
  _FakePlaylistRepository() : super(DatabaseService());

  @override
  Future<List<Playlist>> getAllPlaylists() async => const [];

  @override
  Future<Set<String>> getFavoriteIds() async => const {};

  @override
  Future<List<PlayStat>> getPlayStats() async => const [];

  @override
  Future<List<Track>> getImportedTracks() async => const [];
}

class _FakeLibraryRepository extends LibraryRepository {
  _FakeLibraryRepository({
    required super.playlistRepository,
    required super.permissionService,
  });

  @override
  Future<({List<Track> tracks, bool hasPermission})> loadLibrary() async {
    return (
      tracks: const [
        Track(
          id: 'demo_1',
          uri: 'file:///demo/midnight.mp3',
          filePath: '/demo/midnight.mp3',
          title: 'Midnight Echoes',
          artist: 'Neon Drift',
          album: 'After Hours',
          duration: Duration(minutes: 3, seconds: 42),
          format: 'MP3',
        ),
      ],
      hasPermission: true,
    );
  }
}

void main() {
  testWidgets('SonoraApp renders navigation tabs and library track', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final fakePlaylistRepo = _FakePlaylistRepository();
    final fakeAudioHandler = SonoraAudioHandler(enableNativePlayer: false);
    addTearDown(fakeAudioHandler.disposeHandler);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          playlistRepositoryProvider.overrideWithValue(fakePlaylistRepo),
          audioHandlerProvider.overrideWithValue(fakeAudioHandler),
          mediaPermissionServiceProvider.overrideWithValue(
            _FakePermissionService(),
          ),
          libraryRepositoryProvider.overrideWithValue(
            _FakeLibraryRepository(
              playlistRepository: fakePlaylistRepo,
              permissionService: _FakePermissionService(),
            ),
          ),
        ],
        child: const SonoraApp(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Sonora'), findsOneWidget);
    expect(find.text('Shuffle All'), findsOneWidget);
    expect(find.text('Midnight Echoes'), findsOneWidget);

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    expect(find.text('Songs'), findsOneWidget);
    expect(find.text('Albums'), findsOneWidget);

    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();
    expect(find.text('Liked Songs'), findsOneWidget);
    expect(find.text('Most Played'), findsOneWidget);

    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
