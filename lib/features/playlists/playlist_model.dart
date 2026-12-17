class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    required this.trackIds,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final List<String> trackIds;
  final int createdAt;
  final int updatedAt;

  Playlist copyWith({
    String? name,
    List<String>? trackIds,
    int? updatedAt,
  }) => Playlist(
    id: id,
    name: name ?? this.name,
    trackIds: trackIds ?? this.trackIds,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}
