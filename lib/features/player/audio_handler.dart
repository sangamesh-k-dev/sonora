import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../library/track_model.dart';
import 'audio_energy_service.dart';
import 'playback_queue_logic.dart';

class SonoraAudioHandler extends BaseAudioHandler with SeekHandler {
  SonoraAudioHandler({
    void Function(Track track)? onTrackStarted,
    this.enableNativePlayer = true,
  }) : _onTrackStarted = onTrackStarted {
    _player = enableNativePlayer ? AudioPlayer() : null;
    if (enableNativePlayer) {
      _init();
    }
  }

  final bool enableNativePlayer;
  late final AudioPlayer? _player;
  final void Function(Track track)? _onTrackStarted;
  final AudioEnergyService audioEnergyService = AudioEnergyService();

  QueueState _queueState = const QueueState();
  final StreamController<QueueState> _queueStateController =
      StreamController<QueueState>.broadcast();

  Timer? _sleepTimer;
  bool _sleepAfterCurrentTrack = false;
  DateTime? _sleepEndsAt;
  final StreamController<({DateTime? endsAt, bool afterCurrentTrack})>
  _sleepTimerController = StreamController.broadcast();

  bool _playInterrupted = false;
  StreamSubscription<PlaybackEvent>? _eventSub;
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<int?>? _sessionIdSub;
  StreamSubscription<bool>? _playingVisSub;
  StreamSubscription<void>? _noisySub;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;

  QueueState get currentQueueState => _queueState;
  Stream<QueueState> get queueStateStream => _queueStateController.stream;
  Stream<AudioEnergy> get energyStream => audioEnergyService.stream;
  Stream<Duration> get positionStream =>
      _player?.positionStream ?? const Stream.empty();
  Stream<Duration?> get durationStream =>
      _player?.durationStream ?? const Stream.empty();
  Stream<bool> get playingStream =>
      _player?.playingStream ?? const Stream.empty();
  Stream<double> get speedStream =>
      _player?.speedStream ?? const Stream.empty();
  double get currentSpeed => _player?.speed ?? 1.0;
  bool get isPlaying => _player?.playing ?? false;
  Duration get currentPosition => _player?.position ?? Duration.zero;
  Stream<({DateTime? endsAt, bool afterCurrentTrack})> get sleepTimerStream =>
      _sleepTimerController.stream;

  Future<void> _init() async {
    final player = _player;
    if (player == null) return;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());

      _noisySub = session.becomingNoisyEventStream.listen((_) {
        if (player.playing) {
          pause();
        }
      });

      _interruptionSub = session.interruptionEventStream.listen((event) {
        if (event.begin) {
          switch (event.type) {
            case AudioInterruptionType.duck:
              player.setVolume(0.35);
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              if (player.playing) {
                _playInterrupted = true;
                pause();
              }
          }
        } else {
          switch (event.type) {
            case AudioInterruptionType.duck:
              player.setVolume(1.0);
            case AudioInterruptionType.pause:
              if (_playInterrupted) {
                _playInterrupted = false;
                play();
              }
            case AudioInterruptionType.unknown:
              _playInterrupted = false;
          }
        }
      });
    } catch (e) {
      debugPrint('AudioSession configuration skipped: $e');
    }

    _eventSub = player.playbackEventStream.listen(_broadcastPlaybackState);

    _playerStateSub = player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        _handleTrackCompleted();
      }
    });

    _durationSub = player.durationStream.listen((duration) {
      final current = _queueState.currentTrack;
      if (current != null && duration != null && duration > Duration.zero) {
        final item = _trackToMediaItem(current).copyWith(duration: duration);
        mediaItem.add(item);
      }
    });

    _sessionIdSub = player.androidAudioSessionIdStream.listen((sessionId) {
      if (player.playing && sessionId != null && sessionId > 0) {
        audioEnergyService.startForSession(sessionId);
      }
    });

    _playingVisSub = player.playingStream.listen((playing) {
      if (playing) {
        final sid = player.androidAudioSessionId;
        if (sid != null && sid > 0) {
          audioEnergyService.startForSession(sid);
        }
      } else {
        audioEnergyService.stop();
      }
    });
  }

  MediaItem _trackToMediaItem(Track track) {
    Uri? artUri;
    if (track.artworkPath != null && File(track.artworkPath!).existsSync()) {
      artUri = Uri.file(track.artworkPath!);
    }
    return MediaItem(
      id: track.id,
      title: track.title,
      artist: track.artist,
      album: track.album,
      duration: track.duration > Duration.zero ? track.duration : null,
      artUri: artUri,
      extras: {'uri': track.uri, 'filePath': track.filePath},
    );
  }

  void _emitQueueState(QueueState next) {
    _queueState = next;
    _queueStateController.add(next);
    queue.add(next.tracks.map(_trackToMediaItem).toList());
  }

  Future<void> setQueueAndPlay(
    List<Track> tracks,
    int initialIndex, {
    bool? shuffle,
    Duration? initialPosition,
    bool autoPlay = true,
  }) async {
    if (tracks.isEmpty) return;
    final next = _queueState.setQueue(tracks, initialIndex, shuffle: shuffle);
    _emitQueueState(next);
    await _loadCurrentTrack(
      initialPosition: initialPosition,
      autoPlay: autoPlay,
    );
  }

  Future<void> _loadCurrentTrack({
    Duration? initialPosition,
    bool autoPlay = true,
  }) async {
    final track = _queueState.currentTrack;
    if (track == null) return;

    mediaItem.add(_trackToMediaItem(track));
    final player = _player;
    if (player == null) {
      _onTrackStarted?.call(track);
      return;
    }
    try {
      final uri = track.uri.contains('://')
          ? Uri.parse(track.uri)
          : Uri.file(track.filePath);
      await player.setAudioSource(
        AudioSource.uri(uri),
        initialPosition: initialPosition,
      );
      _onTrackStarted?.call(track);
      if (autoPlay) {
        await play();
      }
    } catch (e) {
      debugPrint('Failed to load audio track ${track.title}: $e');
    }
  }

  Future<void> _handleTrackCompleted() async {
    if (_sleepAfterCurrentTrack) {
      cancelSleepTimer();
      await pause();
      await seek(Duration.zero);
      return;
    }

    final nextIdx = _queueState.nextIndex(fromAutoComplete: true);
    if (nextIdx == null) {
      await pause();
      await seek(Duration.zero);
      return;
    }

    if (nextIdx == _queueState.currentIndex &&
        _queueState.repeatMode == RepeatModeOption.one) {
      await seek(Duration.zero);
      await play();
      return;
    }

    _emitQueueState(_queueState.moveToIndex(nextIdx));
    await _loadCurrentTrack(autoPlay: true);
  }

  @override
  Future<void> play() async {
    _playInterrupted = false;
    await _player?.play();
  }

  @override
  Future<void> pause() async {
    await _player?.pause();
  }

  @override
  Future<void> stop() async {
    cancelSleepTimer();
    await _player?.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async => await _player?.seek(position);

  @override
  Future<void> skipToNext() async {
    final nextIdx = _queueState.nextIndex(fromAutoComplete: false);
    if (nextIdx == null) return;
    _emitQueueState(_queueState.moveToIndex(nextIdx));
    await _loadCurrentTrack(autoPlay: true);
  }

  @override
  Future<void> skipToPrevious() async {
    if ((_player?.position ?? Duration.zero) > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    final prevIdx = _queueState.previousIndex();
    if (prevIdx == null) return;
    _emitQueueState(_queueState.moveToIndex(prevIdx));
    await _loadCurrentTrack(autoPlay: true);
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= _queueState.tracks.length) return;
    _emitQueueState(_queueState.moveToIndex(index));
    await _loadCurrentTrack(autoPlay: true);
  }

  Future<void> togglePlayPause() async {
    if (_player?.playing ?? false) {
      await pause();
    } else {
      await play();
    }
  }

  void toggleShuffle() {
    _emitQueueState(_queueState.toggleShuffle());
  }

  void cycleRepeat() {
    _emitQueueState(_queueState.cycleRepeat());
  }

  @override
  Future<void> setSpeed(double speed) async {
    await _player?.setSpeed(speed.clamp(0.5, 2.0));
  }

  Future<void> playNextInQueue(Track track) async {
    final wasEmpty = _queueState.isEmpty;
    _emitQueueState(_queueState.insertNext(track));
    if (wasEmpty) {
      await _loadCurrentTrack(autoPlay: true);
    }
  }

  Future<void> addToQueue(Track track) async {
    final wasEmpty = _queueState.isEmpty;
    _emitQueueState(_queueState.appendTrack(track));
    if (wasEmpty) {
      await _loadCurrentTrack(autoPlay: true);
    }
  }

  void reorderQueue(int oldIndex, int newIndex) {
    _emitQueueState(_queueState.reorder(oldIndex, newIndex));
  }

  Future<void> removeFromQueue(int index) async {
    final removedCurrent = index == _queueState.currentIndex;
    final next = _queueState.removeAt(index);
    _emitQueueState(next);
    if (next.isEmpty) {
      await _player?.stop();
    } else if (removedCurrent) {
      await _loadCurrentTrack(autoPlay: _player?.playing ?? false);
    }
  }

  void setSleepTimer(Duration duration) {
    _sleepTimer?.cancel();
    _sleepAfterCurrentTrack = false;
    _sleepEndsAt = DateTime.now().add(duration);
    _sleepTimerController.add((endsAt: _sleepEndsAt, afterCurrentTrack: false));
    _sleepTimer = Timer(duration, () {
      _sleepEndsAt = null;
      _sleepTimerController.add((endsAt: null, afterCurrentTrack: false));
      pause();
    });
  }

  void setSleepAfterCurrentTrack() {
    _sleepTimer?.cancel();
    _sleepEndsAt = null;
    _sleepAfterCurrentTrack = true;
    _sleepTimerController.add((endsAt: null, afterCurrentTrack: true));
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndsAt = null;
    _sleepAfterCurrentTrack = false;
    _sleepTimerController.add((endsAt: null, afterCurrentTrack: false));
  }

  void _broadcastPlaybackState(PlaybackEvent event) {
    final player = _player;
    if (player == null) return;
    final playing = player.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: const {
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[player.processingState]!,
        playing: playing,
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: _queueState.currentIndex >= 0
            ? _queueState.currentIndex
            : null,
      ),
    );
  }

  Future<void> disposeHandler() async {
    cancelSleepTimer();
    await audioEnergyService.dispose();
    await _eventSub?.cancel();
    await _playerStateSub?.cancel();
    await _durationSub?.cancel();
    await _sessionIdSub?.cancel();
    await _playingVisSub?.cancel();
    await _noisySub?.cancel();
    await _interruptionSub?.cancel();
    await _queueStateController.close();
    await _sleepTimerController.close();
    await _player?.dispose();
  }
}

Future<SonoraAudioHandler> initSonoraAudioService({
  void Function(Track track)? onTrackStarted,
}) async {
  return AudioService.init(
    builder: () => SonoraAudioHandler(onTrackStarted: onTrackStarted),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.sonora.sonora.channel.audio',
      androidNotificationChannelName: 'Sonora Playback',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );
}
