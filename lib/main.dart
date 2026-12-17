import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/database/database_service.dart';
import 'features/library/library_provider.dart';
import 'features/player/audio_handler.dart';
import 'features/player/player_provider.dart';
import 'features/playlists/playlist_repository.dart';
import 'features/settings/settings_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final dbService = DatabaseService();
  final playlistRepo = PlaylistRepository(dbService);

  final audioHandler = await initSonoraAudioService(
    onTrackStarted: (track) {
      prefs.setString('sonora_last_track_id', track.id);
      playlistRepo.recordPlay(track.id);
    },
  );

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseServiceProvider.overrideWithValue(dbService),
        audioHandlerProvider.overrideWithValue(audioHandler),
      ],
      child: const SonoraApp(),
    ),
  );
}
