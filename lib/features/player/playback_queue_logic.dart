import 'dart:math';

import '../library/track_model.dart';

enum RepeatModeOption {
  off('Repeat Off'),
  all('Repeat All'),
  one('Repeat One');

  const RepeatModeOption(this.label);
  final String label;

  RepeatModeOption get next => switch (this) {
    RepeatModeOption.off => RepeatModeOption.all,
    RepeatModeOption.all => RepeatModeOption.one,
    RepeatModeOption.one => RepeatModeOption.off,
  };
}

class QueueState {
  const QueueState({
    this.tracks = const [],
    this.currentIndex = -1,
    this.shuffleEnabled = false,
    this.repeatMode = RepeatModeOption.off,
    this.shuffleOrder = const [],
  });

  final List<Track> tracks;
  final int currentIndex;
  final bool shuffleEnabled;
  final RepeatModeOption repeatMode;
  final List<int> shuffleOrder;

  Track? get currentTrack =>
      currentIndex >= 0 && currentIndex < tracks.length
          ? tracks[currentIndex]
          : null;

  bool get isEmpty => tracks.isEmpty;

  List<Track> get displayQueue {
    if (!shuffleEnabled || shuffleOrder.length != tracks.length) {
      return tracks;
    }
    return [for (final idx in shuffleOrder) tracks[idx]];
  }

  QueueState setQueue(
    List<Track> newTracks,
    int startIndex, {
    bool? shuffle,
    Random? random,
  }) {
    if (newTracks.isEmpty) {
      return const QueueState();
    }
    final clampedIndex = startIndex.clamp(0, newTracks.length - 1);
    final nextShuffle = shuffle ?? shuffleEnabled;
    final order = _buildShuffleOrder(
      newTracks.length,
      clampedIndex,
      nextShuffle,
      random,
    );
    return QueueState(
      tracks: List.unmodifiable(newTracks),
      currentIndex: clampedIndex,
      shuffleEnabled: nextShuffle,
      repeatMode: repeatMode,
      shuffleOrder: order,
    );
  }

  QueueState toggleShuffle({Random? random}) {
    final nextShuffle = !shuffleEnabled;
    if (tracks.isEmpty) {
      return QueueState(
        tracks: tracks,
        currentIndex: currentIndex,
        shuffleEnabled: nextShuffle,
        repeatMode: repeatMode,
      );
    }
    final anchor = currentIndex.clamp(0, tracks.length - 1);
    return QueueState(
      tracks: tracks,
      currentIndex: currentIndex,
      shuffleEnabled: nextShuffle,
      repeatMode: repeatMode,
      shuffleOrder: _buildShuffleOrder(
        tracks.length,
        anchor,
        nextShuffle,
        random,
      ),
    );
  }

  QueueState cycleRepeat() => QueueState(
    tracks: tracks,
    currentIndex: currentIndex,
    shuffleEnabled: shuffleEnabled,
    repeatMode: repeatMode.next,
    shuffleOrder: shuffleOrder,
  );

  int? nextIndex({bool fromAutoComplete = false}) {
    if (tracks.isEmpty || currentIndex < 0) return null;
    if (repeatMode == RepeatModeOption.one && fromAutoComplete) {
      return currentIndex;
    }

    if (shuffleEnabled && shuffleOrder.length == tracks.length) {
      final pos = shuffleOrder.indexOf(currentIndex);
      if (pos != -1 && pos + 1 < shuffleOrder.length) {
        return shuffleOrder[pos + 1];
      }
      if (repeatMode != RepeatModeOption.off) {
        return shuffleOrder.first;
      }
      return null;
    }

    if (currentIndex + 1 < tracks.length) {
      return currentIndex + 1;
    }
    if (repeatMode != RepeatModeOption.off) {
      return 0;
    }
    return null;
  }

  int? previousIndex() {
    if (tracks.isEmpty || currentIndex < 0) return null;
    if (shuffleEnabled && shuffleOrder.length == tracks.length) {
      final pos = shuffleOrder.indexOf(currentIndex);
      if (pos > 0) return shuffleOrder[pos - 1];
      if (repeatMode != RepeatModeOption.off) return shuffleOrder.last;
      return currentIndex;
    }

    if (currentIndex > 0) return currentIndex - 1;
    if (repeatMode != RepeatModeOption.off) return tracks.length - 1;
    return 0;
  }

  QueueState moveToIndex(int index) {
    if (index < 0 || index >= tracks.length) return this;
    return QueueState(
      tracks: tracks,
      currentIndex: index,
      shuffleEnabled: shuffleEnabled,
      repeatMode: repeatMode,
      shuffleOrder: shuffleOrder,
    );
  }

  QueueState insertNext(Track track) {
    if (tracks.isEmpty) {
      return setQueue([track], 0);
    }
    final updated = [...tracks];
    final insertPos = (currentIndex + 1).clamp(0, updated.length);
    updated.insert(insertPos, track);
    return QueueState(
      tracks: List.unmodifiable(updated),
      currentIndex: currentIndex,
      shuffleEnabled: false,
      repeatMode: repeatMode,
      shuffleOrder: List.generate(updated.length, (i) => i),
    );
  }

  QueueState appendTrack(Track track) {
    if (tracks.isEmpty) {
      return setQueue([track], 0);
    }
    final updated = [...tracks, track];
    return QueueState(
      tracks: List.unmodifiable(updated),
      currentIndex: currentIndex,
      shuffleEnabled: shuffleEnabled,
      repeatMode: repeatMode,
      shuffleOrder: shuffleEnabled
          ? [...shuffleOrder, updated.length - 1]
          : List.generate(updated.length, (i) => i),
    );
  }

  QueueState removeAt(int index) {
    if (index < 0 || index >= tracks.length) return this;
    final currentTrackId = currentTrack?.id;
    final updated = [...tracks]..removeAt(index);
    if (updated.isEmpty) {
      return const QueueState();
    }
    var nextCurrent = currentIndex;
    if (index < currentIndex) {
      nextCurrent = currentIndex - 1;
    } else if (index == currentIndex) {
      nextCurrent = currentIndex.clamp(0, updated.length - 1);
    } else if (currentTrackId != null) {
      final found = updated.indexWhere((t) => t.id == currentTrackId);
      if (found != -1) nextCurrent = found;
    }
    return QueueState(
      tracks: List.unmodifiable(updated),
      currentIndex: nextCurrent,
      shuffleEnabled: false,
      repeatMode: repeatMode,
      shuffleOrder: List.generate(updated.length, (i) => i),
    );
  }

  QueueState reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= tracks.length ||
        newIndex < 0 ||
        newIndex > tracks.length) {
      return this;
    }
    final currentId = currentTrack?.id;
    final updated = [...tracks];
    var targetIndex = newIndex;
    if (oldIndex < targetIndex) {
      targetIndex -= 1;
    }
    final item = updated.removeAt(oldIndex);
    updated.insert(targetIndex, item);

    final nextCurrent = currentId != null
        ? updated.indexWhere((t) => t.id == currentId)
        : currentIndex;
    return QueueState(
      tracks: List.unmodifiable(updated),
      currentIndex: nextCurrent == -1 ? 0 : nextCurrent,
      shuffleEnabled: false,
      repeatMode: repeatMode,
      shuffleOrder: List.generate(updated.length, (i) => i),
    );
  }

  static List<int> _buildShuffleOrder(
    int length,
    int anchorIndex,
    bool shuffle,
    Random? random,
  ) {
    if (!shuffle) return List.generate(length, (i) => i);
    final rng = random ?? Random();
    final others = [
      for (var i = 0; i < length; i++)
        if (i != anchorIndex) i,
    ]..shuffle(rng);
    return [anchorIndex, ...others];
  }
}
