import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../library/track_model.dart';
import '../playlist_provider.dart';

Future<void> showAddToPlaylistSheet(
  BuildContext context,
  WidgetRef ref,
  Track track,
) {
  return showAddMultipleToPlaylistSheet(context, ref, [track]);
}

Future<void> showAddMultipleToPlaylistSheet(
  BuildContext context,
  WidgetRef ref,
  List<Track> tracks,
) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => _AddToPlaylistSheet(tracks: tracks),
  );
}

class _AddToPlaylistSheet extends ConsumerWidget {
  const _AddToPlaylistSheet({required this.tracks});
  final List<Track> tracks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlistsState = ref.watch(playlistsProvider);
    final playlists = playlistsState.playlists;
    final trackIds = tracks.map((t) => t.id).toList();
    final subtitleText = tracks.length == 1
        ? tracks.first.title
        : '${tracks.length} selected songs';

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.72,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Add to Playlist',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                subtitleText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                tileColor: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.14),
                leading: Icon(
                  Icons.add_rounded,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: const Text('New Playlist'),
                onTap: () async {
                  final name = await showCreatePlaylistDialog(context);
                  if (name == null || name.trim().isEmpty) return;
                  final created = await ref
                      .read(playlistsProvider.notifier)
                      .createPlaylist(name);
                  await ref
                      .read(playlistsProvider.notifier)
                      .addTracks(created.id, trackIds);
                  if (context.mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Added ${tracks.length} track(s) to "${created.name}"',
                        ),
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 8),
              if (playlists.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: Text(
                      'No playlists yet. Create your first one above.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: playlists.length,
                    itemBuilder: (context, index) {
                      final playlist = playlists[index];
                      final alreadyIn =
                          tracks.length == 1 &&
                          playlist.trackIds.contains(tracks.first.id);
                      return ListTile(
                        leading: const Icon(Icons.queue_music_rounded),
                        title: Text(playlist.name),
                        subtitle: Text('${playlist.trackIds.length} songs'),
                        trailing: alreadyIn
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: Theme.of(context).colorScheme.secondary,
                              )
                            : null,
                        onTap: () async {
                          await ref
                              .read(playlistsProvider.notifier)
                              .addTracks(playlist.id, trackIds);
                          if (context.mounted) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  alreadyIn
                                      ? 'Already in "${playlist.name}"'
                                      : 'Added ${tracks.length} track(s) to "${playlist.name}"',
                                ),
                              ),
                            );
                          }
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<String?> showCreatePlaylistDialog(
  BuildContext context, {
  String initialName = '',
  String title = 'New Playlist',
  String confirmLabel = 'Create',
}) async {
  final controller = TextEditingController(text: initialName);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          hintText: 'Playlist name',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (val) => Navigator.pop(ctx, val.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controller.text.trim()),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
}
