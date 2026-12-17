import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_service.dart';
import '../../core/permissions/media_permission_service.dart';
import '../playlists/playlist_repository.dart';
import 'library_repository.dart';
import 'track_model.dart';

final databaseServiceProvider = Provider<DatabaseService>((ref) {
  return DatabaseService();
});

final playlistRepositoryProvider = Provider<PlaylistRepository>((ref) {
  return PlaylistRepository(ref.watch(databaseServiceProvider));
});

final mediaPermissionServiceProvider = Provider<MediaPermissionService>((ref) {
  return MediaPermissionService();
});

final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  return LibraryRepository(
    playlistRepository: ref.watch(playlistRepositoryProvider),
    permissionService: ref.watch(mediaPermissionServiceProvider),
  );
});

class LibraryState {
  const LibraryState({
    this.tracks = const [],
    this.isLoading = true,
    this.hasPermission = false,
    this.searchQuery = '',
    this.sortOption = TrackSortOption.titleAsc,
    this.errorMessage,
  });

  final List<Track> tracks;
  final bool isLoading;
  final bool hasPermission;
  final String searchQuery;
  final TrackSortOption sortOption;
  final String? errorMessage;

  List<Track> get filteredTracks {
    final query = searchQuery.trim().toLowerCase();
    final filtered = query.isEmpty
        ? tracks
        : tracks
              .where(
                (t) =>
                    t.title.toLowerCase().contains(query) ||
                    t.artist.toLowerCase().contains(query) ||
                    t.album.toLowerCase().contains(query),
              )
              .toList();
    return LibraryRepository.sortTracks(filtered, sortOption);
  }

  List<AlbumGroup> get albums => LibraryRepository.buildAlbums(filteredTracks);
  List<ArtistGroup> get artists =>
      LibraryRepository.buildArtists(filteredTracks);
  List<FolderGroup> get folders =>
      LibraryRepository.buildFolders(filteredTracks);

  LibraryState copyWith({
    List<Track>? tracks,
    bool? isLoading,
    bool? hasPermission,
    String? searchQuery,
    TrackSortOption? sortOption,
    String? errorMessage,
  }) => LibraryState(
    tracks: tracks ?? this.tracks,
    isLoading: isLoading ?? this.isLoading,
    hasPermission: hasPermission ?? this.hasPermission,
    searchQuery: searchQuery ?? this.searchQuery,
    sortOption: sortOption ?? this.sortOption,
    errorMessage: errorMessage,
  );
}

class LibraryNotifier extends StateNotifier<LibraryState> {
  LibraryNotifier(this._repo, this._permissionService)
    : super(const LibraryState()) {
    refresh();
  }

  final LibraryRepository _repo;
  final MediaPermissionService _permissionService;

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final result = await _repo.loadLibrary();
      state = state.copyWith(
        tracks: result.tracks,
        hasPermission: result.hasPermission,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Could not scan audio library: $e',
      );
    }
  }

  Future<bool> requestPermissionAndScan() async {
    final granted = await _permissionService.requestPermission();
    await refresh();
    return granted;
  }

  Future<int> importLocalFiles() async {
    final imported = await _repo.importAudioFiles();
    if (imported.isNotEmpty) {
      await refresh();
    }
    return imported.length;
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setSortOption(TrackSortOption sort) {
    state = state.copyWith(sortOption: sort);
  }

  Future<int> deleteTracks(List<Track> tracks) async {
    final count = await _repo.deleteTracks(tracks);
    await refresh();
    return count;
  }

  Future<void> restoreHiddenTracks() async {
    await _repo.restoreHiddenTracks();
    await refresh();
  }
}

final libraryProvider = StateNotifierProvider<LibraryNotifier, LibraryState>(
  (ref) => LibraryNotifier(
    ref.watch(libraryRepositoryProvider),
    ref.watch(mediaPermissionServiceProvider),
  ),
);

final trackArtworkProvider = FutureProvider.family<Uint8List?, Track>((
  ref,
  track,
) async {
  final repo = ref.watch(libraryRepositoryProvider);
  return repo.fetchArtwork(track);
});
