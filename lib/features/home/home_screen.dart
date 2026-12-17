import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../library/library_provider.dart';
import '../library/track_model.dart';
import '../library/widgets/artwork_image.dart';
import '../library/widgets/track_tile.dart';
import '../player/player_provider.dart';
import '../playlists/playlist_provider.dart';
import '../settings/settings_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onNavigateToLibrary});

  final VoidCallback onNavigateToLibrary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final libraryState = ref.watch(libraryProvider);
    final recentTracks = ref.watch(recentlyPlayedTracksProvider);
    final mostPlayed = ref.watch(mostPlayedTracksProvider);
    final actions = ref.read(playerActionsProvider);
    final theme = Theme.of(context);

    final tracks = libraryState.tracks;
    final recentlyAdded = [...tracks]
      ..sort((a, b) => (b.dateAdded ?? 0).compareTo(a.dateAdded ?? 0));
    final lastTrack = actions.lastPlayedTrack;

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          floating: true,
          title: const Text('Sonora'),
          actions: [
            IconButton(
              tooltip: 'Import Audio Files',
              onPressed: () async {
                final count = await ref
                    .read(libraryProvider.notifier)
                    .importLocalFiles();
                if (context.mounted && count > 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Imported $count audio file(s)')),
                  );
                }
              },
              icon: const Icon(Icons.add_rounded),
            ),
            IconButton(
              tooltip: 'Settings',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
              ),
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              Text(
                tracks.isEmpty
                    ? 'Add offline music to get started'
                    : '${tracks.length} songs ready offline',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: tracks.isEmpty
                          ? onNavigateToLibrary
                          : () => actions.shuffleAllLibrary(),
                      icon: Icon(
                        tracks.isEmpty
                            ? Icons.library_music_rounded
                            : Icons.shuffle_rounded,
                      ),
                      label: Text(
                        tracks.isEmpty ? 'Open Library' : 'Shuffle All',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final count = await ref
                          .read(libraryProvider.notifier)
                          .importLocalFiles();
                      if (context.mounted && count > 0) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Imported $count track(s)')),
                        );
                      }
                    },
                    icon: const Icon(Icons.folder_open_rounded),
                    label: const Text('Import'),
                  ),
                ],
              ),
              if (lastTrack != null) ...[
                const SizedBox(height: 14),
                Card(
                  child: ListTile(
                    leading: ArtworkImage(
                      track: lastTrack,
                      size: 44,
                      borderRadius: 8,
                    ),
                    title: Text(
                      lastTrack.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      'Resume • ${lastTrack.artist}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Icon(
                      Icons.play_arrow_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    onTap: () {
                      final idx = tracks.indexWhere(
                        (t) => t.id == lastTrack.id,
                      );
                      actions.playTracks(tracks, idx < 0 ? 0 : idx);
                    },
                  ),
                ),
              ],
              if (tracks.isEmpty && !libraryState.isLoading) ...[
                const SizedBox(height: 20),
                _EmptyHomeCard(
                  hasPermission: libraryState.hasPermission,
                  onGrantPermission: () => ref
                      .read(libraryProvider.notifier)
                      .requestPermissionAndScan(),
                  onImportFiles: () =>
                      ref.read(libraryProvider.notifier).importLocalFiles(),
                ),
              ],
              if (recentTracks.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text('Recently Played', style: theme.textTheme.titleLarge),
                const SizedBox(height: 12),
                SizedBox(
                  height: 178,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: recentTracks.take(12).length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final track = recentTracks[index];
                      return _HorizontalTrackCard(
                        track: track,
                        onTap: () => actions.playTracks(recentTracks, index),
                      );
                    },
                  ),
                ),
              ],
              if (mostPlayed.isNotEmpty) ...[
                const SizedBox(height: 22),
                Text('Most Played', style: theme.textTheme.titleLarge),
                const SizedBox(height: 6),
                for (var i = 0; i < mostPlayed.take(5).length; i++)
                  TrackTile(
                    track: mostPlayed[i],
                    onTap: () => actions.playTracks(mostPlayed, i),
                  ),
              ],
              if (recentlyAdded.isNotEmpty) ...[
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Recently Added', style: theme.textTheme.titleLarge),
                    TextButton(
                      onPressed: onNavigateToLibrary,
                      child: const Text('See all'),
                    ),
                  ],
                ),
                for (var i = 0; i < recentlyAdded.take(8).length; i++)
                  TrackTile(
                    track: recentlyAdded[i],
                    onTap: () => actions.playTracks(recentlyAdded, i),
                  ),
              ],
            ]),
          ),
        ),
      ],
    );
  }
}

class _HorizontalTrackCard extends StatelessWidget {
  const _HorizontalTrackCard({required this.track, required this.onTap});

  final Track track;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: SizedBox(
        width: 126,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ArtworkImage(track: track, size: 126, borderRadius: 12, iconSize: 40),
            const SizedBox(height: 8),
            Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(fontSize: 13.5),
            ),
            Text(
              track.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyHomeCard extends StatelessWidget {
  const _EmptyHomeCard({
    required this.hasPermission,
    required this.onGrantPermission,
    required this.onImportFiles,
  });

  final bool hasPermission;
  final VoidCallback onGrantPermission;
  final VoidCallback onImportFiles;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(Icons.headphones_rounded, size: 42),
            const SizedBox(height: 10),
            Text(
              hasPermission
                  ? 'No offline songs found yet'
                  : 'Allow Audio Library Access',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              hasPermission
                  ? 'Import MP3, FLAC, M4A, WAV, or OGG files from your device.'
                  : 'Grant permission to scan device music or import files directly.',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (!hasPermission)
                  FilledButton(
                    onPressed: onGrantPermission,
                    child: const Text('Grant Access'),
                  ),
                FilledButton.tonal(
                  onPressed: onImportFiles,
                  child: const Text('Import Audio Files'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
