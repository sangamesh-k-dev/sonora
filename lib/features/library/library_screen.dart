import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../player/player_provider.dart';
import '../playlists/playlist_provider.dart';
import '../playlists/widgets/add_to_playlist_sheet.dart';
import 'library_provider.dart';
import 'track_model.dart';
import 'widgets/artwork_image.dart';
import 'widgets/track_tile.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selectedIds = {};

  bool get _selectionMode => _selectedIds.isNotEmpty;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _clearSelection() {
    if (_selectedIds.isNotEmpty) {
      setState(() => _selectedIds.clear());
    }
  }

  Future<void> _confirmAndDelete(List<Track> allTracks) async {
    final selected = allTracks
        .where((t) => _selectedIds.contains(t.id))
        .toList();
    if (selected.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${selected.length} song(s)?'),
        content: const Text(
          'Imported audio files will be deleted from Sonora, and device tracks will be removed from your Sonora library.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final handler = ref.read(audioHandlerProvider);
    final queueTracks = handler.currentQueueState.tracks;
    for (var i = queueTracks.length - 1; i >= 0; i--) {
      if (_selectedIds.contains(queueTracks[i].id)) {
        await handler.removeFromQueue(i);
      }
    }

    final count = await ref
        .read(libraryProvider.notifier)
        .deleteTracks(selected);
    await ref.read(playlistsProvider.notifier).load();

    if (mounted) {
      _clearSelection();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Deleted $count song(s)')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final libraryState = ref.watch(libraryProvider);
    final notifier = ref.read(libraryProvider.notifier);
    final actions = ref.read(playerActionsProvider);
    final tracks = libraryState.filteredTracks;
    final theme = Theme.of(context);
    final selectedTracks = tracks
        .where((t) => _selectedIds.contains(t.id))
        .toList();

    return DefaultTabController(
      length: 4,
      child: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverAppBar(
            floating: true,
            pinned: true,
            leading: _selectionMode
                ? IconButton(
                    tooltip: 'Cancel selection',
                    onPressed: _clearSelection,
                    icon: const Icon(Icons.close_rounded),
                  )
                : null,
            title: _selectionMode
                ? Text('${_selectedIds.length} selected')
                : const Text('Library'),
            actions: _selectionMode
                ? [
                    IconButton(
                      tooltip: _selectedIds.length == tracks.length
                          ? 'Deselect All'
                          : 'Select All',
                      onPressed: () {
                        setState(() {
                          if (_selectedIds.length == tracks.length) {
                            _selectedIds.clear();
                          } else {
                            _selectedIds
                              ..clear()
                              ..addAll(tracks.map((t) => t.id));
                          }
                        });
                      },
                      icon: Icon(
                        _selectedIds.length == tracks.length && tracks.isNotEmpty
                            ? Icons.deselect_rounded
                            : Icons.select_all_rounded,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Add to Playlist',
                      onPressed: selectedTracks.isEmpty
                          ? null
                          : () async {
                              await showAddMultipleToPlaylistSheet(
                                context,
                                ref,
                                selectedTracks,
                              );
                              _clearSelection();
                            },
                      icon: const Icon(Icons.playlist_add_rounded),
                    ),
                    IconButton(
                      tooltip: 'Delete Selected',
                      onPressed: () => _confirmAndDelete(tracks),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ]
                : [
                    if (tracks.isNotEmpty)
                      IconButton(
                        tooltip: 'Select Multiple',
                        onPressed: () => _toggleSelection(tracks.first.id),
                        icon: const Icon(Icons.checklist_rounded),
                      ),
                    PopupMenuButton<TrackSortOption>(
                      tooltip: 'Sort',
                      icon: const Icon(Icons.sort_rounded),
                      initialValue: libraryState.sortOption,
                      onSelected: notifier.setSortOption,
                      itemBuilder: (_) => [
                        for (final opt in TrackSortOption.values)
                          PopupMenuItem(value: opt, child: Text(opt.label)),
                      ],
                    ),
                    IconButton(
                      tooltip: 'Import Files',
                      onPressed: () async {
                        final count = await notifier.importLocalFiles();
                        if (context.mounted && count > 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Imported $count track(s)')),
                          );
                        }
                      },
                      icon: const Icon(Icons.add_rounded),
                    ),
                    IconButton(
                      tooltip: 'Rescan',
                      onPressed: notifier.refresh,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(112),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: SizedBox(
                      height: 46,
                      child: TextField(
                        controller: _searchController,
                        onChanged: notifier.setSearchQuery,
                        decoration: InputDecoration(
                          hintText: 'Search songs, artists, or albums',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: libraryState.searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () {
                                    _searchController.clear();
                                    notifier.setSearchQuery('');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: SonoraTheme.surface,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: SonoraTheme.divider,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: SonoraTheme.divider,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  TabBar(
                    dividerColor: SonoraTheme.divider,
                    indicatorColor: theme.colorScheme.primary,
                    labelColor: theme.colorScheme.primary,
                    unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                    tabs: const [
                      Tab(text: 'Songs'),
                      Tab(text: 'Albums'),
                      Tab(text: 'Artists'),
                      Tab(text: 'Folders'),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        body: libraryState.isLoading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _SongsTab(
                    tracks: tracks,
                    hasPermission: libraryState.hasPermission,
                    selectionMode: _selectionMode,
                    selectedIds: _selectedIds,
                    onPlayTrack: (i) {
                      if (_selectionMode) {
                        _toggleSelection(tracks[i].id);
                      } else {
                        actions.playTracks(tracks, i);
                      }
                    },
                    onLongPressTrack: (track) => _toggleSelection(track.id),
                    onGrantPermission: notifier.requestPermissionAndScan,
                    onImport: notifier.importLocalFiles,
                  ),
                  _AlbumsTab(albums: libraryState.albums),
                  _ArtistsTab(artists: libraryState.artists),
                  _FoldersTab(folders: libraryState.folders),
                ],
              ),
      ),
    );
  }
}

class _SongsTab extends StatelessWidget {
  const _SongsTab({
    required this.tracks,
    required this.hasPermission,
    required this.selectionMode,
    required this.selectedIds,
    required this.onPlayTrack,
    required this.onLongPressTrack,
    required this.onGrantPermission,
    required this.onImport,
  });

  final List<Track> tracks;
  final bool hasPermission;
  final bool selectionMode;
  final Set<String> selectedIds;
  final void Function(int index) onPlayTrack;
  final void Function(Track track) onLongPressTrack;
  final VoidCallback onGrantPermission;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.music_off_rounded, size: 48, color: Colors.grey),
              const SizedBox(height: 10),
              Text(
                'No tracks in library',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                hasPermission
                    ? 'Tap Import to load local MP3, FLAC, M4A, WAV, or OGG files.'
                    : 'Grant media permission to auto-discover songs or import files.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                children: [
                  if (!hasPermission)
                    FilledButton(
                      onPressed: onGrantPermission,
                      child: const Text('Grant Access'),
                    ),
                  FilledButton.tonal(
                    onPressed: onImport,
                    child: const Text('Import Audio'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      cacheExtent: 600,
      padding: const EdgeInsets.only(top: 6, bottom: 24),
      itemCount: tracks.length,
      itemBuilder: (context, index) {
        final track = tracks[index];
        return TrackTile(
          track: track,
          selectionMode: selectionMode,
          isSelected: selectedIds.contains(track.id),
          onTap: () => onPlayTrack(index),
          onLongPress: () => onLongPressTrack(track),
        );
      },
    );
  }
}

class _AlbumsTab extends StatelessWidget {
  const _AlbumsTab({required this.albums});
  final List<AlbumGroup> albums;

  @override
  Widget build(BuildContext context) {
    if (albums.isEmpty) {
      return const Center(child: Text('No albums found.'));
    }
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        childAspectRatio: 0.78,
      ),
      itemCount: albums.length,
      itemBuilder: (context, index) {
        final album = albums[index];
        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => _TrackGroupDetailScreen(
                title: album.name,
                subtitle: '${album.artist} • ${album.tracks.length} songs',
                tracks: album.tracks,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (_, constraints) => ArtworkImage(
                    track: album.representativeTrack,
                    size: constraints.maxWidth,
                    borderRadius: 12,
                    iconSize: 44,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                album.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                '${album.artist} • ${album.tracks.length}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ArtistsTab extends StatelessWidget {
  const _ArtistsTab({required this.artists});
  final List<ArtistGroup> artists;

  @override
  Widget build(BuildContext context) {
    if (artists.isEmpty) {
      return const Center(child: Text('No artists found.'));
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 6),
      itemCount: artists.length,
      itemBuilder: (context, index) {
        final artist = artists[index];
        return ListTile(
          leading: const CircleAvatar(
            backgroundColor: SonoraTheme.elevatedSurface,
            child: Icon(Icons.person_rounded),
          ),
          title: Text(artist.name),
          subtitle: Text(
            '${artist.albumCount} album(s) • ${artist.tracks.length} song(s)',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => _TrackGroupDetailScreen(
                title: artist.name,
                subtitle: '${artist.tracks.length} songs',
                tracks: artist.tracks,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FoldersTab extends StatelessWidget {
  const _FoldersTab({required this.folders});
  final List<FolderGroup> folders;

  @override
  Widget build(BuildContext context) {
    if (folders.isEmpty) {
      return const Center(child: Text('No folders found.'));
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 6),
      itemCount: folders.length,
      itemBuilder: (context, index) {
        final folder = folders[index];
        return ListTile(
          leading: const CircleAvatar(
            backgroundColor: SonoraTheme.elevatedSurface,
            child: Icon(Icons.folder_rounded),
          ),
          title: Text(folder.name),
          subtitle: Text('${folder.tracks.length} audio file(s)'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => _TrackGroupDetailScreen(
                title: folder.name,
                subtitle: '${folder.tracks.length} files',
                tracks: folder.tracks,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TrackGroupDetailScreen extends ConsumerWidget {
  const _TrackGroupDetailScreen({
    required this.title,
    required this.subtitle,
    required this.tracks,
  });

  final String title;
  final String subtitle;
  final List<Track> tracks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(playerActionsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (tracks.isNotEmpty)
            IconButton(
              tooltip: 'Shuffle',
              onPressed: () => actions.playTracks(tracks, 0, shuffle: true),
              icon: const Icon(Icons.shuffle_rounded),
            ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: tracks.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  ArtworkImage(
                    track: tracks.firstOrNull,
                    size: 64,
                    borderRadius: 10,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          subtitle,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: tracks.isEmpty
                        ? null
                        : () => actions.playTracks(tracks, 0),
                    child: const Text('Play'),
                  ),
                ],
              ),
            );
          }
          final track = tracks[index - 1];
          return TrackTile(
            track: track,
            onTap: () => actions.playTracks(tracks, index - 1),
          );
        },
      ),
    );
  }
}
