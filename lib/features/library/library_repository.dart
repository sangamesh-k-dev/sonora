import 'dart:convert';
import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/permissions/media_permission_service.dart';
import '../../core/utils/formatters.dart';
import '../playlists/playlist_repository.dart';
import 'track_model.dart';

class LibraryRepository {
  LibraryRepository({
    required PlaylistRepository playlistRepository,
    required MediaPermissionService permissionService,
    OnAudioQuery? audioQuery,
  }) : _playlistRepo = playlistRepository,
       _permissionService = permissionService,
       _audioQuery = audioQuery ?? OnAudioQuery();

  final PlaylistRepository _playlistRepo;
  final MediaPermissionService _permissionService;
  final OnAudioQuery _audioQuery;

  final Map<String, Uint8List?> _artworkCache = {};

  static const supportedExtensions = <String>[
    'mp3',
    'flac',
    'm4a',
    'wav',
    'ogg',
    'aac',
    'opus',
  ];

  Future<({List<Track> tracks, bool hasPermission})> loadLibrary() async {
    final hasPerm = await _permissionService.hasPermission();
    final hiddenIds = await _playlistRepo.getHiddenTrackIds();
    final deviceTracks = <Track>[];

    if (hasPerm && !kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      try {
        final songs = await _audioQuery.querySongs(
          sortType: SongSortType.TITLE,
          orderType: OrderType.ASC_OR_SMALLER,
          uriType: UriType.EXTERNAL,
          ignoreCase: true,
        );

        for (final song in songs) {
          final uri = song.uri;
          if (uri == null || uri.isEmpty) continue;
          final durationMs = song.duration ?? 0;
          if ((song.isMusic ?? true) == false && durationMs < 5000) continue;

          final id = 'device_${song.id}';
          if (hiddenIds.contains(id)) continue;

          final filePath = song.data;
          deviceTracks.add(
            Track(
              id: id,
              uri: uri,
              filePath: filePath,
              title: song.title.trim().isNotEmpty
                  ? song.title.trim()
                  : p.basenameWithoutExtension(filePath),
              artist: (song.artist == null || song.artist == '<unknown>')
                  ? 'Unknown Artist'
                  : song.artist!.trim(),
              album: (song.album == null || song.album == '<unknown>')
                  ? 'Unknown Album'
                  : song.album!.trim(),
              duration: Duration(milliseconds: durationMs),
              mediaStoreId: song.id,
              albumId: song.albumId,
              trackNumber: song.track,
              dateAdded: (song.dateAdded ?? 0) * 1000,
              sizeBytes: song.size,
              format: extractFileFormat(
                song.fileExtension.isNotEmpty
                    ? '.${song.fileExtension}'
                    : filePath,
              ),
              isImported: false,
            ),
          );
        }
      } catch (e) {
        debugPrint('Device audio query failed: $e');
      }
    }

    final importedTracks = await _playlistRepo.getImportedTracks();
    final validImported = <Track>[];
    final seenPaths = deviceTracks.map((t) => t.filePath).toSet();

    for (final track in importedTracks) {
      if (!hiddenIds.contains(track.id) &&
          File(track.filePath).existsSync() &&
          !seenPaths.contains(track.filePath)) {
        validImported.add(track);
        seenPaths.add(track.filePath);
      }
    }

    return (
      tracks: [...deviceTracks, ...validImported],
      hasPermission: hasPerm,
    );
  }

  Future<int> deleteTracks(List<Track> tracks) async {
    if (tracks.isEmpty) return 0;
    final idsToHide = <String>[];
    for (final track in tracks) {
      _artworkCache.remove(track.id);
      if (track.isImported) {
        await _playlistRepo.deleteImportedTrack(track.id);
        try {
          final audioFile = File(track.filePath);
          if (audioFile.existsSync()) await audioFile.delete();
        } catch (e) {
          debugPrint('Could not delete imported file ${track.filePath}: $e');
        }
        if (track.artworkPath != null) {
          try {
            final artFile = File(track.artworkPath!);
            if (artFile.existsSync()) await artFile.delete();
          } catch (_) {}
        }
      } else {
        try {
          final file = File(track.filePath);
          if (file.existsSync()) {
            await file.delete();
          }
        } catch (e) {
          debugPrint('Scoped storage prevented deleting ${track.filePath}: $e');
        }
      }
      idsToHide.add(track.id);
    }
    await _playlistRepo.hideTracks(idsToHide);
    return tracks.length;
  }

  Future<void> restoreHiddenTracks() => _playlistRepo.clearHiddenTracks();

  Future<List<Track>> importAudioFiles() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: supportedExtensions,
    );
    if (files.isEmpty) return const [];

    final docsDir = await getApplicationDocumentsDirectory();
    final musicDir = Directory(p.join(docsDir.path, 'SonoraMusic'));
    if (!musicDir.existsSync()) {
      await musicDir.create(recursive: true);
    }

    final supportDir = await getApplicationSupportDirectory();
    final artDir = Directory(p.join(supportDir.path, 'artwork'));
    if (!artDir.existsSync()) {
      await artDir.create(recursive: true);
    }

    final imported = <Track>[];
    for (final picked in files) {
      final sourcePath = picked.path;
      if (sourcePath == null) continue;
      final sourceFile = File(sourcePath);
      if (!sourceFile.existsSync()) continue;

      final fileName = p.basename(sourcePath);
      final targetPath = p.join(musicDir.path, fileName);
      final targetFile = sourcePath == targetPath
          ? sourceFile
          : await sourceFile.copy(targetPath);

      final trackId =
          'imp_${sha1.convert(utf8.encode(targetFile.path)).toString().substring(0, 16)}';

      String title = p.basenameWithoutExtension(fileName);
      String artist = 'Unknown Artist';
      String album = 'Imported Music';
      Duration duration = Duration.zero;
      int? trackNumber;
      int? bitrate;
      int? sampleRate;
      String? lyrics;
      String? artworkPath;

      try {
        final metadata = readMetadata(targetFile, getImage: true);
        if (metadata.title != null && metadata.title!.trim().isNotEmpty) {
          title = metadata.title!.trim();
        }
        if (metadata.artist != null && metadata.artist!.trim().isNotEmpty) {
          artist = metadata.artist!.trim();
        }
        if (metadata.album != null && metadata.album!.trim().isNotEmpty) {
          album = metadata.album!.trim();
        }
        if (metadata.duration != null) {
          duration = metadata.duration!;
        }
        trackNumber = metadata.trackNumber;
        bitrate = metadata.bitrate;
        sampleRate = metadata.sampleRate;
        lyrics = metadata.lyrics;

        if (metadata.pictures.isNotEmpty) {
          final artFile = File(p.join(artDir.path, '$trackId.jpg'));
          await artFile.writeAsBytes(metadata.pictures.first.bytes);
          artworkPath = artFile.path;
          _artworkCache[trackId] = metadata.pictures.first.bytes;
        }
      } catch (e) {
        debugPrint('Metadata parsing warning for $fileName: $e');
      }

      final stat = await targetFile.stat();
      final track = Track(
        id: trackId,
        uri: Uri.file(targetFile.path).toString(),
        filePath: targetFile.path,
        title: title,
        artist: artist,
        album: album,
        duration: duration,
        trackNumber: trackNumber,
        dateAdded: DateTime.now().millisecondsSinceEpoch,
        sizeBytes: stat.size,
        format: extractFileFormat(targetFile.path),
        bitrate: bitrate,
        sampleRate: sampleRate,
        lyrics: lyrics,
        artworkPath: artworkPath,
        isImported: true,
      );

      await _playlistRepo.upsertImportedTrack(track);
      imported.add(track);
    }

    return imported;
  }

  Future<Uint8List?> fetchArtwork(Track track) async {
    if (_artworkCache.containsKey(track.id)) {
      return _artworkCache[track.id];
    }

    Uint8List? bytes;
    if (track.artworkPath != null) {
      final file = File(track.artworkPath!);
      if (file.existsSync()) {
        bytes = await file.readAsBytes();
      }
    } else if (track.mediaStoreId != null &&
        !kIsWeb &&
        (Platform.isAndroid || Platform.isIOS)) {
      try {
        bytes = await _audioQuery.queryArtwork(
          track.mediaStoreId!,
          ArtworkType.AUDIO,
          format: ArtworkFormat.JPEG,
          size: 512,
        );
      } catch (e) {
        debugPrint('Artwork query failed for ${track.id}: $e');
      }
    } else if (File(track.filePath).existsSync()) {
      try {
        final metadata = readMetadata(File(track.filePath), getImage: true);
        if (metadata.pictures.isNotEmpty) {
          bytes = metadata.pictures.first.bytes;
        }
      } catch (_) {}
    }

    // Keep memory cache bounded cleanly
    if (_artworkCache.length > 200) {
      _artworkCache.remove(_artworkCache.keys.first);
    }
    _artworkCache[track.id] = bytes;
    return bytes;
  }

  static List<Track> sortTracks(List<Track> tracks, TrackSortOption sort) {
    final copy = [...tracks];
    switch (sort) {
      case TrackSortOption.titleAsc:
        copy.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case TrackSortOption.artistAsc:
        copy.sort((a, b) {
          final cmp = a.artist.toLowerCase().compareTo(b.artist.toLowerCase());
          if (cmp != 0) return cmp;
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
      case TrackSortOption.dateAddedDesc:
        copy.sort((a, b) => (b.dateAdded ?? 0).compareTo(a.dateAdded ?? 0));
      case TrackSortOption.durationDesc:
        copy.sort((a, b) => b.duration.compareTo(a.duration));
    }
    return copy;
  }

  static List<AlbumGroup> buildAlbums(List<Track> tracks) {
    final map = <String, List<Track>>{};
    for (final track in tracks) {
      map.putIfAbsent(track.album, () => []).add(track);
    }
    final groups = map.entries.map((entry) {
      final sorted = [...entry.value]
        ..sort((a, b) => (a.trackNumber ?? 999).compareTo(b.trackNumber ?? 999));
      return AlbumGroup(
        name: entry.key,
        artist: sorted.first.artist,
        tracks: sorted,
      );
    }).toList();
    groups.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return groups;
  }

  static List<ArtistGroup> buildArtists(List<Track> tracks) {
    final map = <String, List<Track>>{};
    for (final track in tracks) {
      map.putIfAbsent(track.artist, () => []).add(track);
    }
    final groups = map.entries.map((entry) {
      final albums = entry.value.map((t) => t.album).toSet();
      return ArtistGroup(
        name: entry.key,
        tracks: entry.value,
        albumCount: albums.length,
      );
    }).toList();
    groups.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return groups;
  }

  static List<FolderGroup> buildFolders(List<Track> tracks) {
    final map = <String, List<Track>>{};
    for (final track in tracks) {
      final folder = folderNameFromPath(track.filePath);
      map.putIfAbsent(folder, () => []).add(track);
    }
    final groups = map.entries
        .map((e) => FolderGroup(name: e.key, tracks: e.value))
        .toList();
    groups.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return groups;
  }
}
