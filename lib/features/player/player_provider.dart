import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../library/library_provider.dart';
import '../library/track_model.dart';
import '../playlists/playlist_provider.dart';
import '../settings/settings_provider.dart';
import 'audio_energy_service.dart';
import 'audio_handler.dart';
import 'playback_queue_logic.dart';

final audioHandlerProvider = Provider<SonoraAudioHandler>((ref) {
  throw UnimplementedError('AudioHandler must be overridden in main.dart');
});

final queueStateProvider = StreamProvider<QueueState>((ref) async* {
  final handler = ref.watch(audioHandlerProvider);
  yield handler.currentQueueState;
  yield* handler.queueStateStream;
});

final currentTrackProvider = Provider<Track?>((ref) {
  final queue = ref.watch(queueStateProvider).valueOrNull;
  return queue?.currentTrack ?? ref.watch(audioHandlerProvider).currentQueueState.currentTrack;
});

final isPlayingProvider = StreamProvider<bool>((ref) async* {
  final handler = ref.watch(audioHandlerProvider);
  yield handler.isPlaying;
  yield* handler.playingStream;
});

final positionProvider = StreamProvider<Duration>((ref) async* {
  final handler = ref.watch(audioHandlerProvider);
  yield handler.currentPosition;
  yield* handler.positionStream;
});

final trackDurationProvider = StreamProvider<Duration?>((ref) async* {
  final handler = ref.watch(audioHandlerProvider);
  yield handler.currentQueueState.currentTrack?.duration;
  yield* handler.durationStream;
});

final playbackSpeedProvider = StreamProvider<double>((ref) async* {
  final handler = ref.watch(audioHandlerProvider);
  yield handler.currentSpeed;
  yield* handler.speedStream;
});

final sleepTimerProvider =
    StreamProvider<({DateTime? endsAt, bool afterCurrentTrack})>((ref) {
      return ref.watch(audioHandlerProvider).sleepTimerStream;
    });

final audioEnergyProvider = StreamProvider<AudioEnergy>((ref) async* {
  yield AudioEnergy.zero;
  yield* ref.watch(audioHandlerProvider).energyStream;
});

/// Helper controller that also persists last-played state and play counts.
class PlayerActions {
  PlayerActions(this._ref);
  final Ref _ref;

  static const _lastTrackKey = 'sonora_last_track_id';

  SonoraAudioHandler get _handler => _ref.read(audioHandlerProvider);

  Future<void> playTracks(
    List<Track> tracks,
    int index, {
    bool? shuffle,
  }) async {
    if (tracks.isEmpty) return;
    final prefs = _ref.read(sharedPreferencesProvider);
    final selected = tracks[index.clamp(0, tracks.length - 1)];
    await prefs.setString(_lastTrackKey, selected.id);
    await _handler.setQueueAndPlay(tracks, index, shuffle: shuffle);
  }

  Future<void> shuffleAllLibrary() async {
    final tracks = _ref.read(libraryProvider).tracks;
    if (tracks.isEmpty) return;
    await playTracks(tracks, 0, shuffle: true);
  }

  Track? get lastPlayedTrack {
    final lastId = _ref.read(sharedPreferencesProvider).getString(_lastTrackKey);
    if (lastId == null) return null;
    final tracks = _ref.read(libraryProvider).tracks;
    for (final t in tracks) {
      if (t.id == lastId) return t;
    }
    return null;
  }

  void onTrackStarted(Track track) {
    _ref.read(sharedPreferencesProvider).setString(_lastTrackKey, track.id);
    _ref.read(playlistsProvider.notifier).recordPlay(track.id);
  }
}

final playerActionsProvider = Provider<PlayerActions>(PlayerActions.new);
