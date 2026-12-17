import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../library/library_provider.dart';
import '../library/track_model.dart';
import '../library/widgets/artwork_image.dart';
import '../playlists/playlist_provider.dart';
import '../playlists/widgets/add_to_playlist_sheet.dart';
import '../settings/settings_provider.dart';
import 'audio_energy_service.dart';
import 'audio_handler.dart';
import 'playback_queue_logic.dart';
import 'player_provider.dart';
import 'predictive_beat_engine.dart';
import 'queue_sheet.dart';
import 'torch_service.dart';

class NowPlayingScreen extends ConsumerStatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  ConsumerState<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends ConsumerState<NowPlayingScreen> {
  bool _showLyrics = false;
  List<Color> _artPalette = const [];
  String? _lastColorTrackId;

  PageController? _pageController;
  int _lastSyncedPage = -1;
  bool _ignorePageChange = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      if (!mounted) return;
      final service = ref.read(audioHandlerProvider).audioEnergyService;
      final preferMic = ref.read(settingsProvider).preferLiveMic;
      if (preferMic) {
        await service.setCaptureMode('mic');
      }
      await service.requestLivePermission();
    });
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  Future<void> _updateAmbientPalette(Track track, Uint8List? bytes) async {
    if (_lastColorTrackId == track.id) return;
    _lastColorTrackId = track.id;
    if (bytes == null || bytes.isEmpty) {
      if (mounted) setState(() => _artPalette = const []);
      return;
    }
    final extracted = await extractPaletteColors(bytes, count: 4);
    if (mounted && _lastColorTrackId == track.id) {
      setState(() => _artPalette = extracted);
      if (ref.read(settingsProvider).dynamicPlaybackColor &&
          extracted.isNotEmpty) {
        ref.read(dynamicArtworkColorProvider.notifier).state = extracted.first;
      }
    }
  }

  List<Color> _effectiveAuraColors(Track track) {
    if (_artPalette.length >= 3) {
      return _artPalette;
    }
    final seed = (track.title.hashCode ^ track.artist.hashCode).abs();
    final seedHue = (seed % 360).toDouble();
    final hsl = HSLColor.fromAHSL(1.0, seedHue, 0.82, 0.54);
    return [
      hsl.toColor(),
      hsl.withHue((hsl.hue + 56) % 360).toColor(),
      hsl.withHue((hsl.hue + 150) % 360).toColor(),
      hsl.withHue((hsl.hue + 245) % 360).toColor(),
    ];
  }

  void _ensurePageController(List<Track> displayQueue, Track currentTrack) {
    final targetPage = displayQueue.indexWhere((t) => t.id == currentTrack.id);
    if (targetPage < 0) return;

    if (_pageController == null) {
      _pageController = PageController(
        initialPage: targetPage,
        viewportFraction: 0.9,
      );
      _lastSyncedPage = targetPage;
      return;
    }

    if (_lastSyncedPage != targetPage && _pageController!.hasClients) {
      _lastSyncedPage = targetPage;
      _ignorePageChange = true;
      _pageController!
          .animateToPage(
            targetPage,
            duration: const Duration(milliseconds: 340),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() => _ignorePageChange = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final track = ref.watch(currentTrackProvider);
    final queueState =
        ref.watch(queueStateProvider).valueOrNull ??
        ref.watch(audioHandlerProvider).currentQueueState;
    final isPlaying = ref.watch(isPlayingProvider).valueOrNull ?? false;
    final speed = ref.watch(playbackSpeedProvider).valueOrNull ?? 1.0;
    final favIds = ref.watch(playlistsProvider).favoriteIds;
    final settings = ref.watch(settingsProvider);
    final dynamicEnabled = settings.dynamicPlaybackColor;
    final handler = ref.read(audioHandlerProvider);
    final theme = Theme.of(context);

    if (track == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Nothing is currently playing.')),
      );
    }

    final displayQueue = queueState.displayQueue.isEmpty
        ? [track]
        : queueState.displayQueue;
    _ensurePageController(displayQueue, track);

    final artAsync = ref.watch(trackArtworkProvider(track));
    if (_lastColorTrackId != track.id) {
      artAsync.whenData((bytes) {
        Future.microtask(() => _updateAmbientPalette(track, bytes));
      });
    }

    final isFav = favIds.contains(track.id);
    final baseAccent = settings.customAccentColor ?? SonoraTheme.defaultAccent;
    final auraColors = _effectiveAuraColors(track);
    final accentColor = dynamicEnabled
        ? (_artPalette.isNotEmpty ? _artPalette.first : auraColors.first)
        : baseAccent;
    final onAccent =
        ThemeData.estimateBrightnessForColor(accentColor) == Brightness.light
        ? Colors.black
        : Colors.white;

    return Scaffold(
      body: GestureDetector(
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) > 450) {
            Navigator.pop(context);
          }
        },
        child: Stack(
          children: [
            const Positioned.fill(
              child: ColoredBox(color: SonoraTheme.background),
            ),
            if (dynamicEnabled ||
                settings.customAccentColor != null ||
                settings.torchFlash ||
                settings.bassHaptics)
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: _MusicReactiveAura(
                      trackSeed: track.title.hashCode,
                      colors: auraColors,
                      isPlaying: isPlaying,
                      speed: speed,
                      vibeMode: settings.vibeMode,
                      bassHaptics: settings.bassHaptics,
                      torchFlash: settings.torchFlash,
                    ),
                  ),
                ),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 30,
                          ),
                          onPressed: () => Navigator.pop(context),
                        ),
                        Expanded(
                          child: Text(
                            'Now Playing',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        if (track.lyrics != null &&
                            track.lyrics!.trim().isNotEmpty)
                          IconButton(
                            tooltip: 'Lyrics',
                            onPressed: () =>
                                setState(() => _showLyrics = !_showLyrics),
                            icon: Icon(
                              Icons.lyrics_rounded,
                              color: _showLyrics ? accentColor : Colors.white70,
                            ),
                          ),
                        _VibeControlButton(
                          accentColor: accentColor,
                          handler: handler,
                        ),
                      ],
                    ),
                    const Spacer(),
                    Expanded(
                      flex: 9,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        child: _showLyrics && track.lyrics != null
                            ? Container(
                                key: const ValueKey('lyrics'),
                                width: double.infinity,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: SonoraTheme.surface.withValues(
                                    alpha: 0.82,
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: SonoraTheme.divider,
                                  ),
                                ),
                                child: SingleChildScrollView(
                                  child: Text(
                                    track.lyrics!,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(height: 1.7),
                                  ),
                                ),
                              )
                            : RepaintBoundary(
                                key: const ValueKey('artwork_pager_wrap'),
                                child: PageView.builder(
                                  key: const ValueKey('artwork_pager'),
                                  controller: _pageController,
                                  physics: const BouncingScrollPhysics(),
                                  itemCount: displayQueue.length,
                                  onPageChanged: (page) {
                                    if (_ignorePageChange) return;
                                    _lastSyncedPage = page;
                                    final selected = displayQueue[page];
                                    final realIdx = queueState.tracks
                                        .indexWhere((t) => t.id == selected.id);
                                    if (realIdx != -1 &&
                                        realIdx != queueState.currentIndex) {
                                      handler.skipToQueueItem(realIdx);
                                    }
                                  },
                                  itemBuilder: (context, index) {
                                    final pageTrack = displayQueue[index];
                                    final isActive = pageTrack.id == track.id;
                                    return Center(
                                      child: AnimatedScale(
                                        scale: isActive
                                            ? (isPlaying ? 1.0 : 0.94)
                                            : 0.87,
                                        duration: const Duration(
                                          milliseconds: 280,
                                        ),
                                        curve: Curves.easeOutCubic,
                                        child: LayoutBuilder(
                                          builder: (context, constraints) {
                                            final artSize = constraints
                                                .biggest
                                                .shortestSide
                                                .clamp(160.0, 320.0);
                                            return ArtworkImage(
                                              track: pageTrack,
                                              size: artSize,
                                              borderRadius: 20,
                                              iconSize: 80,
                                            );
                                          },
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      track.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.headlineMedium
                                          ?.copyWith(fontSize: 22),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${track.artist} — ${track.album}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                iconSize: 26,
                                onPressed: () => ref
                                    .read(playlistsProvider.notifier)
                                    .toggleFavorite(track.id),
                                icon: Icon(
                                  isFav
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  color: isFav ? accentColor : Colors.white70,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _SeekBarSection(
                            track: track,
                            accentColor: accentColor,
                            handler: handler,
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                tooltip: 'Shuffle',
                                onPressed: handler.toggleShuffle,
                                icon: Icon(
                                  Icons.shuffle_rounded,
                                  color: queueState.shuffleEnabled
                                      ? accentColor
                                      : Colors.white54,
                                ),
                              ),
                              IconButton(
                                iconSize: 38,
                                onPressed: handler.skipToPrevious,
                                icon: const Icon(Icons.skip_previous_rounded),
                              ),
                              Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: accentColor,
                                ),
                                child: IconButton(
                                  iconSize: 36,
                                  color: onAccent,
                                  onPressed: handler.togglePlayPause,
                                  icon: Icon(
                                    isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                  ),
                                ),
                              ),
                              IconButton(
                                iconSize: 38,
                                onPressed: handler.skipToNext,
                                icon: const Icon(Icons.skip_next_rounded),
                              ),
                              IconButton(
                                tooltip: queueState.repeatMode.label,
                                onPressed: handler.cycleRepeat,
                                icon: Icon(
                                  queueState.repeatMode == RepeatModeOption.one
                                      ? Icons.repeat_one_rounded
                                      : Icons.repeat_rounded,
                                  color:
                                      queueState.repeatMode !=
                                          RepeatModeOption.off
                                      ? accentColor
                                      : Colors.white54,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _UtilityAction(
                                icon: Icons.speed_rounded,
                                label:
                                    '${speed.toStringAsFixed(speed == 1.0 ? 0 : 2)}x',
                                active: speed != 1.0,
                                accentColor: accentColor,
                                onTap: () => _showSpeedSheet(context, speed),
                              ),
                              _SleepUtilityAction(accentColor: accentColor),
                              _UtilityAction(
                                icon: Icons.playlist_add_rounded,
                                label: 'Playlist',
                                accentColor: accentColor,
                                onTap: () => showAddToPlaylistSheet(
                                  context,
                                  ref,
                                  track,
                                ),
                              ),
                              _UtilityAction(
                                icon: Icons.queue_music_rounded,
                                label: 'Queue',
                                accentColor: accentColor,
                                onTap: () => showQueueSheet(context),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSpeedSheet(BuildContext context, double currentSpeed) {
    final handler = ref.read(audioHandlerProvider);
    const speeds = [0.75, 1.0, 1.15, 1.25, 1.5, 2.0];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Playback Speed',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final s in speeds)
                    ChoiceChip(
                      label: Text('${s}x'),
                      selected: (currentSpeed - s).abs() < 0.05,
                      onSelected: (_) {
                        handler.setSpeed(s);
                        Navigator.pop(ctx);
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VibeControlButton extends ConsumerWidget {
  const _VibeControlButton({
    required this.accentColor,
    required this.handler,
  });

  final Color accentColor;
  final SonoraAudioHandler handler;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLive = ref.watch(audioEnergyProvider).valueOrNull?.isLive ?? false;
    return IconButton(
      tooltip: isLive ? 'Live Audio Sync Active' : 'Lighting Vibe & Audio Sync',
      onPressed: () => _showVibeSheet(context, ref),
      icon: Icon(
        Icons.graphic_eq_rounded,
        color: isLive ? accentColor : Colors.white70,
      ),
    );
  }

  void _showVibeSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Consumer(
        builder: (ctx, sheetRef, _) {
          final settings = sheetRef.watch(settingsProvider);
          final notifier = sheetRef.read(settingsProvider.notifier);
          final isLive =
              sheetRef.watch(audioEnergyProvider).valueOrNull?.isLive ?? false;

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.78,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Lighting Vibe',
                          style: Theme.of(ctx).textTheme.titleLarge,
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isLive
                                ? accentColor.withValues(alpha: 0.18)
                                : Colors.white10,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            isLive ? 'LIVE SYNC' : 'PREDICTIVE',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: isLive ? accentColor : Colors.white60,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    for (final mode in RaveVibeMode.values)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          settings.vibeMode == mode
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: settings.vibeMode == mode
                              ? accentColor
                              : Colors.white54,
                        ),
                        title: Text(mode.label),
                        subtitle: Text(mode.subtitle),
                        onTap: () => notifier.setVibeMode(mode),
                      ),
                    const Divider(height: 16),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Live Mic Room Sync'),
                      subtitle: const Text(
                        'Capture sound via mic for Bluetooth / speaker setups',
                      ),
                      value: settings.preferLiveMic,
                      onChanged: (enabled) async {
                        await notifier.setPreferLiveMic(enabled);
                        if (enabled) {
                          final res = await handler.audioEnergyService
                              .requestLivePermissionDetailed(force: true);
                          if (!res.granted && res.permanentlyDenied) {
                            await handler.audioEnergyService
                                .openVisualizerSettings();
                          }
                        }
                        await handler.audioEnergyService.setCaptureMode(
                          enabled ? 'mic' : 'auto',
                        );
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Bass Haptic Thump'),
                      subtitle: const Text(
                        'Subtle vibration pulse on heavy drops',
                      ),
                      value: settings.bassHaptics,
                      onChanged: notifier.setBassHaptics,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Flashlight Beat Flash'),
                      subtitle: const Text(
                        'Sync rear camera flash light to music beats',
                      ),
                      value: settings.torchFlash,
                      onChanged: (enabled) async {
                        if (enabled) {
                          final torch = TorchService();
                          final res = await torch.requestCameraAccessDetailed();
                          if (!res.granted) {
                            if (res.permanentlyDenied) {
                              await handler.audioEnergyService
                                  .openVisualizerSettings();
                            }
                            return;
                          }
                          await torch.pulse(
                            duration: const Duration(milliseconds: 80),
                          );
                        }
                        await notifier.setTorchFlash(enabled);
                      },
                    ),
                    if (!isLive) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: () async {
                            final res = await handler.audioEnergyService
                                .requestLivePermissionDetailed(force: true);
                            if (ctx.mounted &&
                                !res.granted &&
                                res.permanentlyDenied) {
                              await handler.audioEnergyService
                                  .openVisualizerSettings();
                            }
                          },
                          icon: const Icon(Icons.mic_rounded),
                          label: const Text('Allow Audio / Mic Permission'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SeekBarSection extends ConsumerStatefulWidget {
  const _SeekBarSection({
    required this.track,
    required this.accentColor,
    required this.handler,
  });

  final Track track;
  final Color accentColor;
  final SonoraAudioHandler handler;

  @override
  ConsumerState<_SeekBarSection> createState() => _SeekBarSectionState();
}

class _SeekBarSectionState extends ConsumerState<_SeekBarSection> {
  double? _dragValueMs;

  @override
  Widget build(BuildContext context) {
    final position = ref.watch(positionProvider).valueOrNull ?? Duration.zero;
    final streamDuration = ref.watch(trackDurationProvider).valueOrNull;
    final totalDuration =
        (streamDuration != null && streamDuration > Duration.zero)
        ? streamDuration
        : widget.track.duration;
    final totalMs = totalDuration.inMilliseconds.clamp(1, 1 << 30).toDouble();
    final sliderMs = (_dragValueMs ?? position.inMilliseconds.toDouble())
        .clamp(0.0, totalMs);
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SliderTheme(
          data: theme.sliderTheme.copyWith(
            activeTrackColor: widget.accentColor,
            thumbColor: widget.accentColor,
            overlayColor: widget.accentColor.withValues(alpha: 0.18),
          ),
          child: Slider(
            value: sliderMs,
            min: 0,
            max: totalMs,
            onChangeStart: (v) => setState(() => _dragValueMs = v),
            onChanged: (v) => setState(() => _dragValueMs = v),
            onChangeEnd: (v) {
              widget.handler.seek(Duration(milliseconds: v.round()));
              setState(() => _dragValueMs = null);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formatDuration(Duration(milliseconds: sliderMs.round())),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                formatDuration(totalDuration),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SleepUtilityAction extends ConsumerStatefulWidget {
  const _SleepUtilityAction({required this.accentColor});
  final Color accentColor;

  @override
  ConsumerState<_SleepUtilityAction> createState() =>
      _SleepUtilityActionState();
}

class _SleepUtilityActionState extends ConsumerState<_SleepUtilityAction> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _sleepLabel(({DateTime? endsAt, bool afterCurrentTrack})? state) {
    if (state == null) return 'Timer';
    if (state.afterCurrentTrack) return 'End track';
    if (state.endsAt == null) return 'Timer';
    final remaining = state.endsAt!.difference(DateTime.now());
    if (remaining.isNegative) return 'Timer';
    return '${remaining.inMinutes + 1}m';
  }

  @override
  Widget build(BuildContext context) {
    final sleepState = ref.watch(sleepTimerProvider).valueOrNull;
    final active =
        sleepState != null &&
        (sleepState.endsAt != null || sleepState.afterCurrentTrack);
    return _UtilityAction(
      icon: Icons.bedtime_outlined,
      label: _sleepLabel(sleepState),
      active: active,
      accentColor: widget.accentColor,
      onTap: () => _showSleepTimerSheet(context),
    );
  }

  void _showSleepTimerSheet(BuildContext context) {
    final handler = ref.read(audioHandlerProvider);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.75,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ListTile(
                  title: Text(
                    'Sleep Timer',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                  ),
                ),
                for (final mins in const [15, 30, 45, 60])
                  ListTile(
                    leading: const Icon(Icons.timer_outlined),
                    title: Text('$mins minutes'),
                    onTap: () {
                      handler.setSleepTimer(Duration(minutes: mins));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Sleep timer set for $mins min')),
                      );
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.music_off_rounded),
                  title: const Text('Stop after current track'),
                  onTap: () {
                    handler.setSleepAfterCurrentTrack();
                    Navigator.pop(ctx);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.cancel_outlined),
                  title: const Text('Turn off timer'),
                  onTap: () {
                    handler.cancelSleepTimer();
                    Navigator.pop(ctx);
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Isolated 60fps GPU-shader liquid aurora light background driven by
/// [PredictiveBeatEngine] + live Android FFT audio energy.
class _MusicReactiveAura extends ConsumerStatefulWidget {
  const _MusicReactiveAura({
    required this.trackSeed,
    required this.colors,
    required this.isPlaying,
    required this.speed,
    required this.vibeMode,
    required this.bassHaptics,
    required this.torchFlash,
  });

  final int trackSeed;
  final List<Color> colors;
  final bool isPlaying;
  final double speed;
  final RaveVibeMode vibeMode;
  final bool bassHaptics;
  final bool torchFlash;

  @override
  ConsumerState<_MusicReactiveAura> createState() => _MusicReactiveAuraState();
}

class _MusicReactiveAuraState extends ConsumerState<_MusicReactiveAura>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late final PredictiveBeatEngine _engine;
  final TorchService _torchService = TorchService();
  Duration _lastTick = Duration.zero;
  late BeatFrame _frame;
  ui.FragmentProgram? _program;
  int _lastHapticMs = 0;

  @override
  void initState() {
    super.initState();
    _engine = PredictiveBeatEngine(binCount: 16)
      ..resetForTrack(widget.trackSeed);
    _frame = _engine.step(
      dt: 0.016,
      elapsedSeconds: 0,
      isPlaying: false,
      playbackSpeed: 1.0,
      energy: AudioEnergy.zero,
      vibeMode: widget.vibeMode,
    );
    _loadShader();
    _ticker = createTicker(_onTick)..start();
  }

  Future<void> _loadShader() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/liquid_rave.frag',
      );
      if (mounted) setState(() => _program = program);
    } catch (_) {
      // Headless tests or software canvas fall back cleanly to _FallbackWashPainter
    }
  }

  @override
  void didUpdateWidget(covariant _MusicReactiveAura oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trackSeed != widget.trackSeed) {
      _engine.resetForTrack(widget.trackSeed);
    }
    if ((oldWidget.torchFlash && !widget.torchFlash) ||
        (oldWidget.isPlaying && !widget.isPlaying)) {
      _torchService.turnOff();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _lastTick == Duration.zero
        ? 0.016
        : ((elapsed - _lastTick).inMicroseconds / 1000000.0).clamp(0.0, 0.05);
    _lastTick = elapsed;

    final energy = ref.read(audioEnergyProvider).valueOrNull ?? AudioEnergy.zero;
    final nextFrame = _engine.step(
      dt: dt,
      elapsedSeconds: elapsed.inMilliseconds / 1000.0,
      isPlaying: widget.isPlaying,
      playbackSpeed: widget.speed,
      energy: energy,
      vibeMode: widget.vibeMode,
    );

    if (widget.isPlaying && nextFrame.isBeatFrame && nextFrame.bass > 0.42) {
      final nowMs = elapsed.inMilliseconds;
      if (widget.bassHaptics && nowMs - _lastHapticMs > 280) {
        _lastHapticMs = nowMs;
        HapticFeedback.lightImpact();
      }
    }

    if (widget.isPlaying && widget.torchFlash) {
      _torchService.updateFromMusic(
        bass: nextFrame.bass,
        beatPulse: nextFrame.beatPulse,
        isBeatFrame: nextFrame.isBeatFrame,
        isClubMode: widget.vibeMode == RaveVibeMode.club,
      );
    }

    if (!widget.isPlaying &&
        nextFrame.bass <= 0.004 &&
        nextFrame.mid <= 0.004 &&
        nextFrame.treble <= 0.004 &&
        nextFrame.beatPulse <= 0.004) {
      return;
    }

    setState(() => _frame = nextFrame);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _torchService.dispose();
    super.dispose();
  }

  /// Keeps the song's own palette colors authentic with only a subtle gentle
  /// warmth breath rather than jumping across unrelated rainbow colors.
  Color _blendSongColor(Color base, double subtleOffset) {
    final hsl = HSLColor.fromColor(base);
    final gentleShift = math.sin(_frame.phase * 0.35) * 12.0 + subtleOffset;
    return hsl
        .withHue((hsl.hue + gentleShift + 360.0) % 360.0)
        .withSaturation(hsl.saturation.clamp(0.48, 0.90))
        .withLightness((0.48 + _frame.bass * 0.08).clamp(0.38, 0.62))
        .toColor();
  }

  @override
  Widget build(BuildContext context) {
    final c0 = _blendSongColor(widget.colors[0], 0);
    final c1 = _blendSongColor(widget.colors[1 % widget.colors.length], 6);
    final c2 = _blendSongColor(widget.colors[2 % widget.colors.length], -6);

    return SizedBox.expand(
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _program != null
                ? _LiquidShaderPainter(
                    program: _program!,
                    frame: _frame,
                    isPlaying: widget.isPlaying,
                    colors: [c0, c1, c2],
                  )
                : _FallbackWashPainter(
                    frame: _frame,
                    isPlaying: widget.isPlaying,
                    colors: [c0, c1, c2],
                  ),
          ),
          if (widget.vibeMode != RaveVibeMode.ambient)
            CustomPaint(
              painter: _EdgeAmbientPainter(
                frame: _frame,
                isPlaying: widget.isPlaying,
                vibeMode: widget.vibeMode,
                colors: [c0, c1, c2],
              ),
            ),
        ],
      ),
    );
  }
}

/// Renders soft 16-band screen-edge ambient light glows synced directly to the
/// live FFT spectrum without harsh laser lines or circular rings.
class _EdgeAmbientPainter extends CustomPainter {
  const _EdgeAmbientPainter({
    required this.frame,
    required this.isPlaying,
    required this.vibeMode,
    required this.colors,
  });

  final BeatFrame frame;
  final bool isPlaying;
  final RaveVibeMode vibeMode;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (!isPlaying && frame.bass <= 0.02) return;
    final spec = frame.spectrum;
    if (spec.isEmpty) return;

    final isClub = vibeMode == RaveVibeMode.club;
    final power = (isClub ? 1.0 : 0.72) * frame.intensityGate;
    final w = size.width;
    final h = size.height;

    const segCount = 8;
    for (var i = 0; i < segCount; i++) {
      final y = (i + 0.5) / segCount * h * 0.80 + h * 0.08;
      final leftEnergy = spec[i % spec.length];
      final rightEnergy = spec[(i + 8) % spec.length];
      final leftCol = colors[i % colors.length];
      final rightCol = colors[(i + 1) % colors.length];

      if (leftEnergy > 0.06) {
        final r = 46.0 + leftEnergy * 72.0;
        final p = Paint()
          ..shader = RadialGradient(
            colors: [
              leftCol.withValues(
                alpha: ((0.18 + leftEnergy * 0.44) * power).clamp(0.0, 0.68),
              ),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: Offset(0, y), radius: r));
        canvas.drawCircle(Offset(0, y), r, p);
      }
      if (rightEnergy > 0.06) {
        final r = 46.0 + rightEnergy * 72.0;
        final p = Paint()
          ..shader = RadialGradient(
            colors: [
              rightCol.withValues(
                alpha: ((0.18 + rightEnergy * 0.44) * power).clamp(0.0, 0.68),
              ),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: Offset(w, y), radius: r));
        canvas.drawCircle(Offset(w, y), r, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EdgeAmbientPainter oldDelegate) => true;
}

class _LiquidShaderPainter extends CustomPainter {
  const _LiquidShaderPainter({
    required this.program,
    required this.frame,
    required this.isPlaying,
    required this.colors,
  });

  final ui.FragmentProgram program;
  final BeatFrame frame;
  final bool isPlaying;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final shader = program.fragmentShader();
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);
    shader.setFloat(2, frame.phase);
    shader.setFloat(3, frame.bass);
    shader.setFloat(4, frame.mid);
    shader.setFloat(5, frame.treble);
    shader.setFloat(6, frame.beatPulse);
    shader.setFloat(7, isPlaying ? frame.intensityGate : 0.25);

    shader.setFloat(8, colors[0].r);
    shader.setFloat(9, colors[0].g);
    shader.setFloat(10, colors[0].b);

    shader.setFloat(11, colors[1].r);
    shader.setFloat(12, colors[1].g);
    shader.setFloat(13, colors[1].b);

    shader.setFloat(14, colors[2].r);
    shader.setFloat(15, colors[2].g);
    shader.setFloat(16, colors[2].b);

    final paint = Paint()..shader = shader;
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _LiquidShaderPainter oldDelegate) => true;
}

class _FallbackWashPainter extends CustomPainter {
  const _FallbackWashPainter({
    required this.frame,
    required this.isPlaying,
    required this.colors,
  });

  final BeatFrame frame;
  final bool isPlaying;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = isPlaying ? 0.35 * frame.intensityGate : 0.16;
    final t = frame.phase * 0.28;
    for (var i = 0; i < colors.length; i++) {
      final center = Alignment(
        -0.3 + i * 0.3 + 0.18 * math.sin(t + i),
        -0.32 + 0.14 * math.cos(t + i),
      ).alongSize(size);
      final r = size.longestSide * 0.62;
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            colors[i].withValues(alpha: alpha.clamp(0.0, 0.7)),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: r));
      canvas.drawCircle(center, r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _FallbackWashPainter oldDelegate) => true;
}

class _UtilityAction extends StatelessWidget {
  const _UtilityAction({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.accentColor,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color accentColor;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? accentColor : Colors.white70;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: 4),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
