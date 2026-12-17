import 'package:flutter_test/flutter_test.dart';
import 'package:sonora/features/player/audio_energy_service.dart';
import 'package:sonora/features/player/predictive_beat_engine.dart';

void main() {
  test('PredictiveBeatEngine detects beat onsets and tracks BPM & hue shift', () {
    final engine = PredictiveBeatEngine(binCount: 16)..resetForTrack(42);
    final initialBpm = engine.estimatedBpm;
    expect(initialBpm, inInclusiveRange(94.0, 172.0));

    // Feed quiet frames then a strong kick spike at 0.5s intervals (120 BPM)
    var frame = engine.step(
      dt: 0.016,
      elapsedSeconds: 0.016,
      isPlaying: true,
      playbackSpeed: 1.0,
      energy: const AudioEnergy(
        bass: 0.12,
        mid: 0.15,
        treble: 0.10,
        overall: 0.13,
        spectrum: [0.1, 0.1, 0.1, 0.1],
        isLive: true,
      ),
    );
    final startHue = frame.hueShift;

    // Simulate 0.5s passing then strong kick
    for (var i = 0; i < 30; i++) {
      frame = engine.step(
        dt: 0.016,
        elapsedSeconds: 0.032 + i * 0.016,
        isPlaying: true,
        playbackSpeed: 1.0,
        energy: AudioEnergy(
          bass: i == 29 ? 0.92 : 0.14,
          mid: 0.3,
          treble: 0.4,
          overall: i == 29 ? 0.65 : 0.2,
          spectrum: List.filled(16, i == 29 ? 0.85 : 0.2),
          isLive: true,
        ),
      );
    }

    expect(frame.beatPulse, greaterThan(0.7));
    expect(frame.shockwave, lessThan(0.3));
    expect(frame.hueShift, isNot(equals(startHue)));
    expect(frame.spectrum.length, 16);
  });

  test('PredictiveBeatEngine decays smoothly when paused', () {
    final engine = PredictiveBeatEngine(binCount: 16);
    var frame = engine.step(
      dt: 0.016,
      elapsedSeconds: 0.5,
      isPlaying: true,
      playbackSpeed: 1.0,
      energy: const AudioEnergy(
        bass: 0.85,
        mid: 0.6,
        treble: 0.5,
        overall: 0.7,
        isLive: true,
      ),
    );
    expect(frame.bass, greaterThan(0.3));

    for (var i = 0; i < 60; i++) {
      frame = engine.step(
        dt: 0.016,
        elapsedSeconds: 0.5 + i * 0.016,
        isPlaying: false,
        playbackSpeed: 1.0,
        energy: AudioEnergy.zero,
      );
    }
    expect(frame.bass, lessThan(0.01));
    expect(frame.beatPulse, equals(0.0));
  });
}
