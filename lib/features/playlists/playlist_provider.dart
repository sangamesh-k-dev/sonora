import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/database_service.dart';
import '../library/library_provider.dart';
import '../library/track_model.dart';
import 'playlist_model.dart';
import 'playlist_repository.dart';

class PlaylistsState {
  const PlaylistsState({
    this.playlists = const [],
    this.favoriteIds = const {},
    this.playStats = const [],
    this.isLoading = true,
  });

  final List<Playlist> playlists;
  final Set<String> favoriteIds;
  final List<PlayStat> playStats;
  final bool isLoading;

  PlaylistsState copyWith({
    List<Playlist>? playlists,
    Set<String>? favoriteIds,
    List<PlayStat>? playStats,
    bool? isLoading,
  }) => PlaylistsState(
    playlists: playlists ?? this.playlists,
    favoriteIds: favoriteIds ?? this.favoriteIds,
    playStats: playStats ?? this.playStats,
    isLoading: isLoading ?? this.isLoading,
  );
}

class PlaylistsNotifier extends StateNotifier<PlaylistsState> {
  PlaylistsNotifier(this._repo) : super(const PlaylistsState()) {
    load();
  }

  final PlaylistRepository _repo;

  Future<void> load() async {
    final playlists = await _repo.getAllPlaylists();
    final favorites = await _repo.getFavoriteIds();
    final stats = await _repo.getPlayStats();
    state = PlaylistsState(
      playlists: playlists,
      favoriteIds: favorites,
      playStats: stats,
      isLoading: false,
    );
  }

  Future<Playlist> createPlaylist(String name) async {
    final created = await _repo.createPlaylist(name);
    await load();
    return created;
  }

  Future<void> renamePlaylist(String id, String name) async {
    await _repo.renamePlaylist(id, name);
    await load();
  }

  Future<void> deletePlaylist(String id) async {
    await _repo.deletePlaylist(id);
    await load();
  }

  Future<void> addTrack(String playlistId, String trackId) async {
    await _repo.addTrackToPlaylist(playlistId, trackId);
    await load();
  }

  Future<void> removeTrack(String playlistId, String trackId) async {
    await _repo.removeTrackFromPlaylist(playlistId, trackId);
    await load();
  }

  Future<void> removeTracks(
    String playlistId,
    Iterable<String> trackIds,
  ) async {
    await _repo.removeTracksFromPlaylist(playlistId, trackIds);
    await load();
  }

  Future<void> addTracks(
    String playlistId,
    Iterable<String> trackIds,
  ) async {
    await _repo.addTracksToPlaylist(playlistId, trackIds);
    await load();
  }

  Future<void> reorderTracks(
    String playlistId,
    List<String> orderedIds,
  ) async {
    await _repo.reorderPlaylistTracks(playlistId, orderedIds);
    await load();
  }

  Future<bool> toggleFavorite(String trackId) async {
    final isFav = await _repo.toggleFavorite(trackId);
    await load();
    return isFav;
  }

  Future<void> recordPlay(String trackId) async {
    await _repo.recordPlay(trackId);
    final stats = await _repo.getPlayStats();
    state = state.copyWith(playStats: stats);
  }
}

final playlistsProvider =
    StateNotifierProvider<PlaylistsNotifier, PlaylistsState>((ref) {
      return PlaylistsNotifier(ref.watch(playlistRepositoryProvider));
    });

final favoriteTracksProvider = Provider<List<Track>>((ref) {
  final tracks = ref.watch(libraryProvider).tracks;
  final favIds = ref.watch(playlistsProvider).favoriteIds;
  return tracks.where((t) => favIds.contains(t.id)).toList();
});

final recentlyPlayedTracksProvider = Provider<List<Track>>((ref) {
  final tracks = ref.watch(libraryProvider).tracks;
  final stats = ref.watch(playlistsProvider).playStats;
  final byId = {for (final t in tracks) t.id: t};
  return [
    for (final stat in stats)
      if (byId.containsKey(stat.trackId)) byId[stat.trackId]!,
  ];
});

final mostPlayedTracksProvider = Provider<List<Track>>((ref) {
  final tracks = ref.watch(libraryProvider).tracks;
  final stats = [...ref.watch(playlistsProvider).playStats]
    ..sort((a, b) => b.playCount.compareTo(a.playCount));
  final byId = {for (final t in tracks) t.id: t};
  return [
    for (final stat in stats)
      if (byId.containsKey(stat.trackId)) byId[stat.trackId]!,
  ];
});
