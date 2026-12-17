import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/core/utils/formatters.dart';
import 'package:sonora/features/library/library_repository.dart';
import 'package:sonora/features/library/track_model.dart';

void main() {
  test('formatters output clean readable values', () {
    expect(formatDuration(Duration.zero), '0:00');
    expect(formatDuration(const Duration(seconds: 65)), '1:05');
    expect(formatDuration(const Duration(hours: 1, minutes: 2, seconds: 9)), '1:02:09');
    expect(formatBitrate(320000), '320 kbps');
    expect(formatBitrate(320), '320 kbps');
    expect(extractFileFormat('/music/song.flac'), 'FLAC');
    expect(folderNameFromPath('/storage/emulated/0/Download/song.mp3'), 'Download');
  });

  test('LibraryRepository groups and sorts tracks properly', () {
    const tracks = [
      Track(
        id: '1',
        uri: 'file:///a/z.mp3',
        filePath: '/Music/Synth/z.mp3',
        title: 'Zebra',
        artist: 'Beta',
        album: 'Night',
        duration: Duration(seconds: 120),
        trackNumber: 2,
      ),
      Track(
        id: '2',
        uri: 'file:///a/a.mp3',
        filePath: '/Music/Synth/a.mp3',
        title: 'Alpha',
        artist: 'AlphaArtist',
        album: 'Night',
        duration: Duration(seconds: 240),
        trackNumber: 1,
      ),
    ];

    final sortedTitle = LibraryRepository.sortTracks(
      tracks,
      TrackSortOption.titleAsc,
    );
    expect(sortedTitle.first.title, 'Alpha');

    final sortedDuration = LibraryRepository.sortTracks(
      tracks,
      TrackSortOption.durationDesc,
    );
    expect(sortedDuration.first.id, '2');

    final albums = LibraryRepository.buildAlbums(tracks);
    expect(albums.length, 1);
    expect(albums.first.tracks.first.trackNumber, 1);

    final artists = LibraryRepository.buildArtists(tracks);
    expect(artists.length, 2);

    final folders = LibraryRepository.buildFolders(tracks);
    expect(folders.length, 1);
    expect(folders.first.name, 'Synth');
  });
}
