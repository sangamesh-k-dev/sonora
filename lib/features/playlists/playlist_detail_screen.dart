import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../library/library_provider.dart';
import '../library/track_model.dart';
import '../library/widgets/artwork_image.dart';
import '../library/widgets/track_tile.dart';
import '../player/player_provider.dart';
import 'playlist_model.dart';
import 'playlist_provider.dart';
import 'widgets/add_to_playlist_sheet.dart';

class PlaylistDetailScreen extends ConsumerStatefulWidget {
  const PlaylistDetailScreen({
    super.key,
    required this.title,
    this.playlistId,
    this.smartTracks,
  });

  final String title;
  final String? playlistId;
  final List<Track>? smartTracks;

  @override
  ConsumerState<PlaylistDetailScreen> createState() =>
      _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends ConsumerState<PlaylistDetailScreen> {
  final Set<String> _selectedIds = {};

  bool get _selectionMode => _selectedIds.isNotEmpty;

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final allTracks = ref.watch(libraryProvider).tracks;
    final playlistsState = ref.watch(playlistsProvider);
    final actions = ref.read(playerActionsProvider);

    Playlist? customPlaylist;
    if (widget.playlistId != null) {
      for (final p in playlistsState.playlists) {
        if (p.id == widget.playlistId) {
          customPlaylist = p;
          break;
        }
      }
    }

    final byId = {for (final t in allTracks) t.id: t};
    final tracks = customPlaylist != null
        ? [
            for (final id in customPlaylist.trackIds)
              if (byId.containsKey(id)) byId[id]!,
          ]
        : (widget.smartTracks ?? const <Track>[]);

    final displayTitle = customPlaylist?.name ?? widget.title;

    return Scaffold(
      appBar: AppBar(
        leading: _selectionMode
            ? IconButton(
                onPressed: () => setState(() => _selectedIds.clear()),
                icon: const Icon(Icons.close_rounded),
              )
            : null,
        title: _selectionMode
            ? Text('${_selectedIds.length} selected')
            : Text(displayTitle),
        actions: _selectionMode
            ? [
                if (customPlaylist != null)
                  IconButton(
                    tooltip: 'Remove Selected',
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final count = _selectedIds.length;
                      await ref
                          .read(playlistsProvider.notifier)
                          .removeTracks(customPlaylist!.id, _selectedIds);
                      if (mounted) {
                        setState(() => _selectedIds.clear());
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text('Removed $count song(s) from playlist'),
                          ),
                        );
                      }
                    },
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ]
            : [
                if (tracks.isNotEmpty)
                  IconButton(
                    tooltip: 'Shuffle',
                    onPressed: () =>
                        actions.playTracks(tracks, 0, shuffle: true),
                    icon: const Icon(Icons.shuffle_rounded),
                  ),
                if (customPlaylist != null)
                  PopupMenuButton<String>(
                    onSelected: (value) async {
                      final pl = customPlaylist!;
                      if (value == 'rename') {
                        final newName = await showCreatePlaylistDialog(
                          context,
                          initialName: pl.name,
                          title: 'Rename Playlist',
                          confirmLabel: 'Save',
                        );
                        if (newName != null && newName.isNotEmpty) {
                          await ref
                              .read(playlistsProvider.notifier)
                              .renamePlaylist(pl.id, newName);
                        }
                      } else if (value == 'delete') {
                        await ref
                            .read(playlistsProvider.notifier)
                            .deletePlaylist(pl.id);
                        if (context.mounted) Navigator.pop(context);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'rename', child: Text('Rename')),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete Playlist'),
                      ),
                    ],
                  ),
              ],
      ),
      body: tracks.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.queue_music_rounded,
                      size: 54,
                      color: Colors.grey,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No tracks here yet',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Use the menu on any song in your Library to add tracks.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Row(
                    children: [
                      ArtworkImage(
                        track: tracks.first,
                        size: 64,
                        borderRadius: 12,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayTitle,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(
                              '${tracks.length} song(s)',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () => actions.playTracks(tracks, 0),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play'),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: customPlaylist != null && !_selectionMode
                      ? ReorderableListView.builder(
                          padding: const EdgeInsets.only(top: 6, bottom: 24),
                          itemCount: tracks.length,
                          onReorder: (oldIndex, newIndex) {
                            final ids = [...customPlaylist!.trackIds];
                            var target = newIndex;
                            if (oldIndex < target) target -= 1;
                            final moved = ids.removeAt(oldIndex);
                            ids.insert(target, moved);
                            ref
                                .read(playlistsProvider.notifier)
                                .reorderTracks(customPlaylist.id, ids);
                          },
                          itemBuilder: (context, index) {
                            final track = tracks[index];
                            return Dismissible(
                              key: ValueKey('${customPlaylist!.id}_${track.id}'),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 20),
                                color: Colors.redAccent.withValues(alpha: 0.3),
                                child: const Icon(Icons.delete_outline_rounded),
                              ),
                              onDismissed: (_) => ref
                                  .read(playlistsProvider.notifier)
                                  .removeTrack(customPlaylist!.id, track.id),
                              child: TrackTile(
                                track: track,
                                onTap: () => actions.playTracks(tracks, index),
                                onLongPress: () => _toggleSelection(track.id),
                                trailing: ReorderableDragStartListener(
                                  index: index,
                                  child: const Icon(Icons.drag_handle_rounded),
                                ),
                              ),
                            );
                          },
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.only(top: 6, bottom: 24),
                          itemCount: tracks.length,
                          itemBuilder: (context, index) {
                            final track = tracks[index];
                            return TrackTile(
                              track: track,
                              selectionMode: _selectionMode,
                              isSelected: _selectedIds.contains(track.id),
                              onTap: () {
                                if (_selectionMode) {
                                  _toggleSelection(track.id);
                                } else {
                                  actions.playTracks(tracks, index);
                                }
                              },
                              onLongPress: customPlaylist != null
                                  ? () => _toggleSelection(track.id)
                                  : null,
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
