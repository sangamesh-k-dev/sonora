enum TrackSortOption {
  titleAsc('Title (A–Z)'),
  artistAsc('Artist (A–Z)'),
  dateAddedDesc('Recently Added'),
  durationDesc('Longest First');

  const TrackSortOption(this.label);
  final String label;
}

class Track {
  const Track({
    required this.id,
    required this.uri,
    required this.filePath,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    this.mediaStoreId,
    this.albumId,
    this.trackNumber,
    this.dateAdded,
    this.sizeBytes,
    this.format = 'AUDIO',
    this.bitrate,
    this.sampleRate,
    this.lyrics,
    this.artworkPath,
    this.isImported = false,
  });

  final String id;
  final String uri;
  final String filePath;
  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final int? mediaStoreId;
  final int? albumId;
  final int? trackNumber;
  final int? dateAdded;
  final int? sizeBytes;
  final String format;
  final int? bitrate;
  final int? sampleRate;
  final String? lyrics;
  final String? artworkPath;
  final bool isImported;

  Map<String, Object?> toDbMap() => {
    'id': id,
    'uri': uri,
    'file_path': filePath,
    'title': title,
    'artist': artist,
    'album': album,
    'duration_ms': duration.inMilliseconds,
    'track_number': trackNumber,
    'date_added': dateAdded ?? DateTime.now().millisecondsSinceEpoch,
    'size_bytes': sizeBytes,
    'format': format,
    'bitrate': bitrate,
    'sample_rate': sampleRate,
    'lyrics': lyrics,
    'artwork_path': artworkPath,
  };

  factory Track.fromDbMap(Map<String, Object?> map) => Track(
    id: map['id']! as String,
    uri: map['uri']! as String,
    filePath: map['file_path']! as String,
    title: map['title']! as String,
    artist: (map['artist'] as String?) ?? 'Unknown Artist',
    album: (map['album'] as String?) ?? 'Unknown Album',
    duration: Duration(milliseconds: (map['duration_ms'] as int?) ?? 0),
    trackNumber: map['track_number'] as int?,
    dateAdded: map['date_added'] as int?,
    sizeBytes: map['size_bytes'] as int?,
    format: (map['format'] as String?) ?? 'AUDIO',
    bitrate: map['bitrate'] as int?,
    sampleRate: map['sample_rate'] as int?,
    lyrics: map['lyrics'] as String?,
    artworkPath: map['artwork_path'] as String?,
    isImported: true,
  );

  Track copyWith({
    Duration? duration,
    String? artworkPath,
    String? lyrics,
  }) => Track(
    id: id,
    uri: uri,
    filePath: filePath,
    title: title,
    artist: artist,
    album: album,
    duration: duration ?? this.duration,
    mediaStoreId: mediaStoreId,
    albumId: albumId,
    trackNumber: trackNumber,
    dateAdded: dateAdded,
    sizeBytes: sizeBytes,
    format: format,
    bitrate: bitrate,
    sampleRate: sampleRate,
    lyrics: lyrics ?? this.lyrics,
    artworkPath: artworkPath ?? this.artworkPath,
    isImported: isImported,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Track && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class AlbumGroup {
  const AlbumGroup({
    required this.name,
    required this.artist,
    required this.tracks,
  });

  final String name;
  final String artist;
  final List<Track> tracks;

  Track get representativeTrack => tracks.first;
}

class ArtistGroup {
  const ArtistGroup({
    required this.name,
    required this.tracks,
    required this.albumCount,
  });

  final String name;
  final List<Track> tracks;
  final int albumCount;
}

class FolderGroup {
  const FolderGroup({
    required this.name,
    required this.tracks,
  });

  final String name;
  final List<Track> tracks;
}
