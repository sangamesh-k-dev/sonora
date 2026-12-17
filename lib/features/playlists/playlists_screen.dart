import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../library/library_provider.dart';
import '../library/track_model.dart';
import '../library/widgets/artwork_image.dart';
import '../player/player_provider.dart';
import 'playlist_detail_screen.dart';
import 'playlist_provider.dart';
import 'widgets/add_to_playlist_sheet.dart';

class PlaylistsScreen extends ConsumerWidget {
  const PlaylistsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlistsState = ref.watch(playlistsProvider);
    final favorites = ref.watch(favoriteTracksProvider);
    final recent = ref.watch(recentlyPlayedTracksProvider);
    final mostPlayed = ref.watch(mostPlayedTracksProvider);
    final allTracks = ref.watch(libraryProvider).tracks;
    final actions = ref.read(playerActionsProvider);
    final byId = {for (final t in allTracks) t.id: t};
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          floating: true,
          title: const Text('Playlists'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.tonalIcon(
                onPressed: () async {
                  final name = await showCreatePlaylistDialog(context);
                  if (name != null && name.isNotEmpty) {
                    await ref
                        .read(playlistsProvider.notifier)
                        .createPlaylist(name);
                  }
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New'),
              ),
            ),
          ],
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              // Featured Liked Songs hero card
              _FeaturedPlaylistCard(
                title: 'Liked Songs',
                subtitle: favorites.isEmpty
                    ? 'Heart songs you love to collect them here'
                    : '${favorites.length} favorite track(s)',
                tracks: favorites,
                accentColor: accent,
                icon: Icons.favorite_rounded,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => PlaylistDetailScreen(
                      title: 'Liked Songs',
                      smartTracks: favorites,
                    ),
                  ),
                ),
                onPlay: favorites.isEmpty
                    ? null
                    : () => actions.playTracks(favorites, 0),
              ),
              const SizedBox(height: 12),
              // Most Played & Recently Played row
              Row(
                children: [
                  Expanded(
                    child: _SmartPlaylistMiniCard(
                      title: 'Most Played',
                      countLabel: '${mostPlayed.length} songs',
                      icon: Icons.local_fire_department_rounded,
                      leadTrack: mostPlayed.firstOrNull,
                      accentColor: accent,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => PlaylistDetailScreen(
                            title: 'Most Played',
                            smartTracks: mostPlayed,
                          ),
                        ),
                      ),
                      onPlay: mostPlayed.isEmpty
                          ? null
                          : () => actions.playTracks(mostPlayed, 0),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _SmartPlaylistMiniCard(
                      title: 'Recently Played',
                      countLabel: '${recent.length} songs',
                      icon: Icons.history_rounded,
                      leadTrack: recent.firstOrNull,
                      accentColor: accent,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => PlaylistDetailScreen(
                            title: 'Recently Played',
                            smartTracks: recent,
                          ),
                        ),
                      ),
                      onPlay: recent.isEmpty
                          ? null
                          : () => actions.playTracks(recent, 0),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 26),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Your Collection', style: theme.textTheme.titleLarge),
                  Text(
                    '${playlistsState.playlists.length} playlist(s)',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (playlistsState.playlists.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      children: [
                        Icon(
                          Icons.library_add_rounded,
                          size: 38,
                          color: accent.withValues(alpha: 0.8),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Create your first custom playlist',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Group your favorite offline tracks into mixes with custom ordering.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: () async {
                            final name = await showCreatePlaylistDialog(context);
                            if (name != null && name.isNotEmpty) {
                              await ref
                                  .read(playlistsProvider.notifier)
                                  .createPlaylist(name);
                            }
                          },
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Create Playlist'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.80,
                  ),
                  itemCount: playlistsState.playlists.length,
                  itemBuilder: (context, index) {
                    final pl = playlistsState.playlists[index];
                    final plTracks = [
                      for (final id in pl.trackIds)
                        if (byId.containsKey(id)) byId[id]!,
                    ];
                    return _PlaylistMosaicGridCard(
                      name: pl.name,
                      tracks: plTracks,
                      accentColor: accent,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => PlaylistDetailScreen(
                            title: pl.name,
                            playlistId: pl.id,
                          ),
                        ),
                      ),
                      onPlay: plTracks.isEmpty
                          ? null
                          : () => actions.playTracks(plTracks, 0),
                    );
                  },
                ),
            ]),
          ),
        ),
      ],
    );
  }
}

class _FeaturedPlaylistCard extends StatelessWidget {
  const _FeaturedPlaylistCard({
    required this.title,
    required this.subtitle,
    required this.tracks,
    required this.accentColor,
    required this.icon,
    required this.onTap,
    this.onPlay,
  });

  final String title;
  final String subtitle;
  final List<Track> tracks;
  final Color accentColor;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onAccent =
        ThemeData.estimateBrightnessForColor(accentColor) == Brightness.light
        ? Colors.black
        : Colors.white;

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              accentColor.withValues(alpha: 0.22),
              SonoraTheme.surface,
            ],
          ),
          border: Border.all(color: accentColor.withValues(alpha: 0.30)),
        ),
        child: Row(
          children: [
            _ArtworkCollage(
              tracks: tracks,
              size: 72,
              fallbackIcon: icon,
              accentColor: accentColor,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (onPlay != null)
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  color: onAccent,
                  onPressed: onPlay,
                  icon: const Icon(Icons.play_arrow_rounded),
                ),
              )
            else
              const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }
}

class _SmartPlaylistMiniCard extends StatelessWidget {
  const _SmartPlaylistMiniCard({
    required this.title,
    required this.countLabel,
    required this.icon,
    required this.leadTrack,
    required this.accentColor,
    required this.onTap,
    this.onPlay,
  });

  final String title;
  final String countLabel;
  final IconData icon;
  final Track? leadTrack;
  final Color accentColor;
  final VoidCallback onTap;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: SonoraTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: SonoraTheme.divider),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (leadTrack != null)
                  ArtworkImage(track: leadTrack, size: 42, borderRadius: 10)
                else
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: SonoraTheme.elevatedSurface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: accentColor, size: 22),
                  ),
                const Spacer(),
                if (onPlay != null)
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: Icon(
                      Icons.play_circle_fill_rounded,
                      size: 32,
                      color: accentColor,
                    ),
                    onPressed: onPlay,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 2),
            Text(countLabel, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _PlaylistMosaicGridCard extends StatelessWidget {
  const _PlaylistMosaicGridCard({
    required this.name,
    required this.tracks,
    required this.accentColor,
    required this.onTap,
    this.onPlay,
  });

  final String name;
  final List<Track> tracks;
  final Color accentColor;
  final VoidCallback onTap;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onAccent =
        ThemeData.estimateBrightnessForColor(accentColor) == Brightness.light
        ? Colors.black
        : Colors.white;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: SonoraTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: SonoraTheme.divider),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (_, constraints) {
                  final size = constraints.biggest.shortestSide;
                  return Stack(
                    children: [
                      Center(
                        child: _ArtworkCollage(
                          tracks: tracks,
                          size: size,
                          fallbackIcon: Icons.queue_music_rounded,
                          accentColor: accentColor,
                        ),
                      ),
                      if (onPlay != null)
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: GestureDetector(
                            onTap: onPlay,
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: accentColor,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.play_arrow_rounded,
                                size: 22,
                                color: onAccent,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
            Text(
              '${tracks.length} song(s)',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ArtworkCollage extends StatelessWidget {
  const _ArtworkCollage({
    required this.tracks,
    required this.size,
    required this.fallbackIcon,
    required this.accentColor,
  });

  final List<Track> tracks;
  final double size;
  final IconData fallbackIcon;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: SonoraTheme.elevatedSurface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(fallbackIcon, size: size * 0.42, color: accentColor),
      );
    }

    if (tracks.length < 4) {
      return ArtworkImage(
        track: tracks.first,
        size: size,
        borderRadius: 12,
        iconSize: size * 0.4,
      );
    }

    final tileSize = (size - 2) / 2;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: size,
        height: size,
        child: Column(
          children: [
            Row(
              children: [
                ArtworkImage(track: tracks[0], size: tileSize, borderRadius: 0),
                const SizedBox(width: 2),
                ArtworkImage(track: tracks[1], size: tileSize, borderRadius: 0),
              ],
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                ArtworkImage(track: tracks[2], size: tileSize, borderRadius: 0),
                const SizedBox(width: 2),
                ArtworkImage(track: tracks[3], size: tileSize, borderRadius: 0),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
