import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/features/library/track_model.dart';
import 'package:sonora/features/player/playback_queue_logic.dart';

Track _track(String id) => Track(
  id: id,
  uri: 'file:///music/$id.mp3',
  filePath: '/music/$id.mp3',
  title: 'Song $id',
  artist: 'Artist $id',
  album: 'Album 1',
  duration: const Duration(minutes: 3),
);

void main() {
  final tracks = [_track('1'), _track('2'), _track('3'), _track('4')];

  group('QueueState', () {
    test('setQueue initializes tracks and currentTrack', () {
      final state = const QueueState().setQueue(tracks, 1);
      expect(state.currentIndex, 1);
      expect(state.currentTrack?.id, '2');
      expect(state.nextIndex(), 2);
      expect(state.previousIndex(), 0);
    });

    test('repeat modes advance and wrap as expected', () {
      var state = const QueueState().setQueue(tracks, 3);
      expect(state.nextIndex(), isNull);

      state = state.cycleRepeat();
      expect(state.repeatMode, RepeatModeOption.all);
      expect(state.nextIndex(), 0);
      expect(state.moveToIndex(0).previousIndex(), 3);

      state = state.cycleRepeat();
      expect(state.repeatMode, RepeatModeOption.one);
      expect(state.nextIndex(fromAutoComplete: true), 3);
      expect(state.nextIndex(fromAutoComplete: false), 0);
    });

    test('shuffle keeps anchor track first in shuffleOrder', () {
      final state = const QueueState().setQueue(
        tracks,
        2,
        shuffle: true,
        random: Random(42),
      );
      expect(state.shuffleEnabled, isTrue);
      expect(state.shuffleOrder.first, 2);
      expect(state.shuffleOrder.toSet(), {0, 1, 2, 3});
    });

    test('insertNext and appendTrack update queue safely', () {
      final extra = _track('99');
      var state = const QueueState().setQueue(tracks, 1);
      state = state.insertNext(extra);
      expect(state.tracks[2].id, '99');
      expect(state.currentTrack?.id, '2');

      final tail = _track('100');
      state = state.appendTrack(tail);
      expect(state.tracks.last.id, '100');
    });

    test('reorder and removeAt preserve current track index', () {
      var state = const QueueState().setQueue(tracks, 2); // '3'
      state = state.reorder(0, 4); // move '1' to end -> [2, 3, 4, 1]
      expect(state.currentTrack?.id, '3');
      expect(state.currentIndex, 1);

      state = state.removeAt(0); // remove '2' -> [3, 4, 1]
      expect(state.currentTrack?.id, '3');
      expect(state.currentIndex, 0);
    });
  });
}
