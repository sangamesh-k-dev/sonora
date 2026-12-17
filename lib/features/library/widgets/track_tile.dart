import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/formatters.dart';
import '../../player/player_provider.dart';
import '../../playlists/playlist_provider.dart';
import '../../playlists/widgets/add_to_playlist_sheet.dart';
import '../track_model.dart';
import 'artwork_image.dart';
import 'playing_visualizer.dart';

class TrackTile extends ConsumerWidget {
  const TrackTile({
    super.key,
    required this.track,
    required this.onTap,
    this.onLongPress,
    this.selectionMode = false,
    this.isSelected = false,
    this.trailing,
  });

  final Track track;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool selectionMode;
  final bool isSelected;
  final Widget? trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentTrack = ref.watch(currentTrackProvider);
    final isCurrent = currentTrack?.id == track.id;
    final isPlaying = ref.watch(isPlayingProvider).valueOrNull ?? false;
    final favIds = ref.watch(playlistsProvider).favoriteIds;
    final isFav = favIds.contains(track.id);
    final theme = Theme.of(context);
    final highlighted = selectionMode ? isSelected : isCurrent;

    return ListTile(
      onTap: onTap,
      onLongPress: onLongPress,
      selected: highlighted,
      selectedTileColor: theme.colorScheme.primary.withValues(
        alpha: selectionMode ? 0.14 : 0.08,
      ),
      leading: Stack(
        alignment: Alignment.center,
        children: [
          ArtworkImage(track: track, size: 48, borderRadius: 8),
          if (isCurrent && !selectionMode)
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: PlayingVisualizer(
                  isPlaying: isPlaying,
                  color: theme.colorScheme.primary,
                  size: 18,
                ),
              ),
            ),
        ],
      ),
      title: Text(
        track.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleMedium?.copyWith(
          color: isCurrent && !selectionMode ? theme.colorScheme.primary : null,
          fontSize: 15,
        ),
      ),
      subtitle: Text(
        '${track.artist} • ${formatDuration(track.duration)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall,
      ),
      trailing: selectionMode
          ? Icon(
              isSelected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: isSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            )
          : trailing ??
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isFav)
                      Padding(
                        padding: const EdgeInsets.only(right: 2),
                        child: Icon(
                          Icons.favorite_rounded,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    IconButton(
                      icon: const Icon(Icons.more_vert_rounded, size: 20),
                      onPressed: () => _showTrackActions(context, ref, isFav),
                    ),
                  ],
                ),
    );
  }

  void _showTrackActions(BuildContext context, WidgetRef ref, bool isFav) {
    final handler = ref.read(audioHandlerProvider);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.78,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: ArtworkImage(track: track, size: 46, borderRadius: 8),
                  title: Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${track.artist} • ${track.album}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Divider(height: 8),
                ListTile(
                  leading: const Icon(Icons.playlist_play_rounded),
                  title: const Text('Play Next'),
                  onTap: () {
                    handler.playNextInQueue(track);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Playing "${track.title}" next')),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.add_to_queue_rounded),
                  title: const Text('Add to Queue'),
                  onTap: () {
                    handler.addToQueue(track);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Added "${track.title}" to queue'),
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.playlist_add_rounded),
                  title: const Text('Add to Playlist'),
                  onTap: () {
                    Navigator.pop(ctx);
                    showAddToPlaylistSheet(context, ref, track);
                  },
                ),
                ListTile(
                  leading: Icon(
                    isFav
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    color: isFav ? Theme.of(context).colorScheme.primary : null,
                  ),
                  title: Text(
                    isFav ? 'Remove from Liked Songs' : 'Add to Liked Songs',
                  ),
                  onTap: () {
                    ref.read(playlistsProvider.notifier).toggleFavorite(track.id);
                    Navigator.pop(ctx);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('Track Info'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showTrackInfoDialog(context);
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

  void _showTrackInfoDialog(BuildContext context) {
    final bitrate = formatBitrate(track.bitrate);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Track Details'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _infoRow('Title', track.title),
            _infoRow('Artist', track.artist),
            _infoRow('Album', track.album),
            _infoRow('Duration', formatDuration(track.duration)),
            _infoRow('Format', track.format),
            if (bitrate.isNotEmpty) _infoRow('Bitrate', bitrate),
            if (track.sampleRate != null)
              _infoRow('Sample Rate', '${track.sampleRate} Hz'),
            _infoRow('Path', track.filePath),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: RichText(
      text: TextSpan(
        style: const TextStyle(fontSize: 13, color: Color(0xFFD0D4E4)),
        children: [
          TextSpan(
            text: '$label: ',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          TextSpan(text: value),
        ],
      ),
    ),
  );
}
