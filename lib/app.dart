import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'core/utils/formatters.dart';
import 'features/home/home_screen.dart';
import 'features/library/library_provider.dart';
import 'features/library/library_screen.dart';
import 'features/library/track_model.dart';
import 'features/player/mini_player.dart';
import 'features/player/player_provider.dart';
import 'features/playlists/playlist_provider.dart';
import 'features/playlists/playlists_screen.dart';
import 'features/settings/settings_provider.dart';

class SonoraApp extends ConsumerStatefulWidget {
  const SonoraApp({super.key});

  @override
  ConsumerState<SonoraApp> createState() => _SonoraAppState();
}

class _SonoraAppState extends ConsumerState<SonoraApp> {
  String? _lastExtractedTrackId;

  Future<void> _extractOnce(Track track) async {
    if (_lastExtractedTrackId == track.id) return;
    _lastExtractedTrackId = track.id;
    final bytes = await ref.read(libraryRepositoryProvider).fetchArtwork(track);
    if (!mounted || ref.read(currentTrackProvider)?.id != track.id) return;
    if (bytes == null || bytes.isEmpty) {
      ref.read(dynamicArtworkColorProvider.notifier).state = null;
      return;
    }
    final color = await extractDominantColor(bytes);
    if (mounted && ref.read(currentTrackProvider)?.id == track.id) {
      ref.read(dynamicArtworkColorProvider.notifier).state = color;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final currentTrack = ref.watch(currentTrackProvider);

    final playbackColor = settings.dynamicPlaybackColor && currentTrack != null
        ? ref.watch(dynamicArtworkColorProvider)
        : null;

    ref.listen(currentTrackProvider, (prev, next) {
      if (next == null) {
        _lastExtractedTrackId = null;
        ref.read(dynamicArtworkColorProvider.notifier).state = null;
      } else if (prev?.id != next.id) {
        if (ref.read(settingsProvider).dynamicPlaybackColor) {
          _extractOnce(next);
        }
        Future<void>.delayed(const Duration(milliseconds: 250), () {
          if (mounted) {
            ref.read(playlistsProvider.notifier).load();
          }
        });
      }
    });

    return MaterialApp(
      title: 'Sonora',
      debugShowCheckedModeBanner: false,
      themeAnimationDuration: const Duration(milliseconds: 350),
      theme: SonoraTheme.build(
        baseAccent: settings.customAccentColor,
        playbackColor: playbackColor,
      ),
      home: const SonoraShell(),
    );
  }
}

class SonoraShell extends StatefulWidget {
  const SonoraShell({super.key});

  @override
  State<SonoraShell> createState() => _SonoraShellState();
}

class _SonoraShellState extends State<SonoraShell> {
  int _selectedIndex = 0;
  bool _showBottomNav = true;

  bool _handleScroll(UserScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification.direction == ScrollDirection.reverse && _showBottomNav) {
      setState(() => _showBottomNav = false);
    } else if (notification.direction == ScrollDirection.forward &&
        !_showBottomNav) {
      setState(() => _showBottomNav = true);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(
        onNavigateToLibrary: () => setState(() {
          _selectedIndex = 1;
          _showBottomNav = true;
        }),
      ),
      const LibraryScreen(),
      const PlaylistsScreen(),
    ];

    return Scaffold(
      body: NotificationListener<UserScrollNotification>(
        onNotification: _handleScroll,
        child: IndexedStack(index: _selectedIndex, children: screens),
      ),
      bottomNavigationBar: Container(
        color: SonoraTheme.surface,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const MiniPlayer(),
              ClipRect(
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  heightFactor: _showBottomNav ? 1.0 : 0.0,
                  child: Container(
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: SonoraTheme.divider, width: 1),
                      ),
                    ),
                    child: NavigationBar(
                      selectedIndex: _selectedIndex,
                      onDestinationSelected: (idx) => setState(() {
                        _selectedIndex = idx;
                        _showBottomNav = true;
                      }),
                      destinations: const [
                        NavigationDestination(
                          icon: Icon(Icons.home_outlined),
                          selectedIcon: Icon(Icons.home_rounded),
                          label: 'Home',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.library_music_outlined),
                          selectedIcon: Icon(Icons.library_music_rounded),
                          label: 'Library',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.queue_music_outlined),
                          selectedIcon: Icon(Icons.queue_music_rounded),
                          label: 'Playlists',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
