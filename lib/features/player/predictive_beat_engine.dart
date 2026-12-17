import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import '../settings/settings_provider.dart';
import 'audio_energy_service.dart';

class BeatFrame {
  const BeatFrame({
    required this.bass,
    required this.mid,
    required this.treble,
    required this.beatPulse,
    required this.isBeatFrame,
    required this.anticipation,
    required this.shockwave,
    required this.phase,
    required this.hueShift,
    required this.intensityGate,
    required this.estimatedBpm,
    required this.spectrum,
  });

  final double bass;
  final double mid;
  final double treble;
  final double beatPulse;
  final bool isBeatFrame;
  final double anticipation;
  final double shockwave;
  final double phase;
  final double hueShift;
  final double intensityGate;
  final double estimatedBpm;
  final List<double> spectrum;
}

/// Real-time + predictive beat tracker, energy gate, and spectral motion engine.
///
/// Tracks incoming FFT bass/mid/treble peaks, estimates tempo (BPM) from
/// inter-beat intervals, gates brightness during quiet sections, blooms on drops,
/// and shifts hues smoothly according to the active [RaveVibeMode].
class PredictiveBeatEngine {
  PredictiveBeatEngine({int binCount = 16})
    : _bins = List<double>.filled(binCount, 0.0);

  final List<double> _bins;
  final List<double> _recentIntervalsSec = [];

  double _smoothBass = 0;
  double _smoothMid = 0;
  double _smoothTreble = 0;
  double _rollingBass = 0.22;
  double _rollingOverall = 0.22;
  double _beatPulse = 0;
  double _shockwave = 1.0;
  double _auraPhase = 0;
  double _hueShift = 0;
  double _intensityGate = 0.25;

  double _estimatedBpm = 118.0;
  double _beatPhase = 0.0;
  double _timeSinceLastOnsetSec = 1.0;

  double get estimatedBpm => _estimatedBpm;

  void resetForTrack(int seed) {
    final normalizedSeed = seed.abs();
    _estimatedBpm = 94.0 + (normalizedSeed % 44);
    _recentIntervalsSec.clear();
    _beatPhase = 0;
    _timeSinceLastOnsetSec = 0.5;
  }

  BeatFrame step({
    required double dt,
    required double elapsedSeconds,
    required bool isPlaying,
    required double playbackSpeed,
    required AudioEnergy energy,
    RaveVibeMode vibeMode = RaveVibeMode.mildRave,
  }) {
    final safeDt = dt.clamp(0.001, 0.05);
    double targetBass = 0;
    double targetMid = 0;
    double targetTreble = 0;
    bool firedBeatThisStep = false;

    if (isPlaying) {
      _timeSinceLastOnsetSec += safeDt;
      final beatFreqHz = (_estimatedBpm / 60.0) * playbackSpeed;
      _beatPhase = (_beatPhase + safeDt * beatFreqHz) % 1.0;

      if (energy.isLive) {
        targetBass = energy.bass;
        targetMid = energy.mid;
        targetTreble = energy.treble;

        _rollingBass = lerpDouble(_rollingBass, targetBass, 0.06) ?? 0.22;
        _rollingOverall =
            lerpDouble(_rollingOverall, energy.overall, 0.04) ?? 0.22;

        final isKick =
            targetBass > (_rollingBass * 1.16 + 0.05) && targetBass > 0.22;

        if (isKick && _timeSinceLastOnsetSec > 0.24) {
          _recordOnset(_timeSinceLastOnsetSec);
          _triggerBeat(targetBass, vibeMode);
          firedBeatThisStep = true;
        }
      } else {
        final beatWave = math.pow(
          0.5 + 0.5 * math.cos(_beatPhase * 2 * math.pi),
          5,
        ).toDouble();
        final offBeat = math.pow(
          0.5 - 0.5 * math.cos(_beatPhase * 2 * math.pi),
          3,
        ).toDouble();
        targetBass = 0.14 + 0.72 * beatWave;
        targetMid =
            0.20 +
            0.38 * (0.5 + 0.5 * math.sin(elapsedSeconds * 2.4 * playbackSpeed)) +
            0.22 * offBeat;
        targetTreble =
            0.18 +
            0.40 * offBeat +
            0.20 * (0.5 + 0.5 * math.cos(elapsedSeconds * 4.8 * playbackSpeed));

        if (_beatPhase < safeDt * beatFreqHz * 1.5 &&
            _timeSinceLastOnsetSec > 0.28) {
          _triggerBeat(0.68, vibeMode);
          firedBeatThisStep = true;
        }
      }
    }

    _smoothBass =
        lerpDouble(
          _smoothBass,
          targetBass,
          targetBass > _smoothBass ? 0.52 : 0.16,
        ) ??
        0;
    _smoothMid =
        lerpDouble(
          _smoothMid,
          targetMid,
          targetMid > _smoothMid ? 0.42 : 0.14,
        ) ??
        0;
    _smoothTreble =
        lerpDouble(
          _smoothTreble,
          targetTreble,
          targetTreble > _smoothTreble ? 0.45 : 0.15,
        ) ??
        0;

    final beatDecay = switch (vibeMode) {
      RaveVibeMode.ambient => 2.6,
      RaveVibeMode.mildRave => 3.8,
      RaveVibeMode.club => 4.8,
    };
    _beatPulse = firedBeatThisStep
        ? 1.0
        : (_beatPulse - safeDt * beatDecay).clamp(0.0, 1.0);
    _shockwave = (_shockwave + safeDt * 1.65).clamp(0.0, 1.2);

    // Energy-gated intensity: quiet verses stay calm/dark, drops bloom richly
    final targetGate = !isPlaying
        ? 0.20
        : switch (vibeMode) {
            RaveVibeMode.ambient => 0.55 + _smoothMid * 0.25,
            RaveVibeMode.mildRave =>
              energy.isLive
                  ? (0.28 + energy.overall * 0.85 + _beatPulse * 0.25).clamp(
                      0.24,
                      1.15,
                    )
                  : 0.72 + _beatPulse * 0.25,
            RaveVibeMode.club =>
              energy.isLive
                  ? (0.35 + energy.overall * 1.05 + _beatPulse * 0.40).clamp(
                      0.30,
                      1.35,
                    )
                  : 0.88 + _beatPulse * 0.35,
          };
    _intensityGate =
        lerpDouble(
          _intensityGate,
          targetGate,
          targetGate > _intensityGate ? 0.25 : 0.08,
        ) ??
        0.5;

    for (var i = 0; i < _bins.length; i++) {
      double targetBin = 0;
      if (isPlaying) {
        if (energy.isLive && i < energy.spectrum.length) {
          targetBin = energy.spectrum[i];
        } else {
          final norm = i / (_bins.length - 1);
          final bandEnergy =
              (1.0 - norm) * targetBass +
              (1.0 - (norm - 0.5).abs() * 2) * targetMid * 0.6 +
              norm * targetTreble;
          final ripple =
              0.5 + 0.5 * math.sin(_auraPhase * 2.2 + i * 0.65);
          targetBin = (bandEnergy * (0.55 + 0.45 * ripple)).clamp(0.0, 1.0);
        }
      }
      final lerpFactor = targetBin > _bins[i] ? 0.50 : 0.18;
      _bins[i] = lerpDouble(_bins[i], targetBin, lerpFactor) ?? 0.0;
    }

    if (isPlaying) {
      final modeScale = switch (vibeMode) {
        RaveVibeMode.ambient => 0.42,
        RaveVibeMode.mildRave => 0.90,
        RaveVibeMode.club => 1.35,
      };
      final motionSpeed =
          (0.65 + _smoothMid * 1.35 + _smoothTreble * 1.7 + _beatPulse * 1.2) *
          modeScale;
      _auraPhase += safeDt * motionSpeed * playbackSpeed;

      final hueDriftRate = switch (vibeMode) {
        RaveVibeMode.ambient => 10.0,
        RaveVibeMode.mildRave => 26.0 + _smoothTreble * 48.0,
        RaveVibeMode.club => 48.0 + _smoothTreble * 85.0,
      };
      _hueShift = (_hueShift + safeDt * hueDriftRate) % 360.0;
    }

    final anticipation = isPlaying && _beatPhase > 0.82
        ? ((_beatPhase - 0.82) / 0.18).clamp(0.0, 1.0)
        : 0.0;

    return BeatFrame(
      bass: _smoothBass,
      mid: _smoothMid,
      treble: _smoothTreble,
      beatPulse: _beatPulse,
      isBeatFrame: firedBeatThisStep,
      anticipation: anticipation,
      shockwave: _shockwave,
      phase: _auraPhase,
      hueShift: _hueShift,
      intensityGate: _intensityGate,
      estimatedBpm: _estimatedBpm,
      spectrum: List<double>.unmodifiable(_bins),
    );
  }

  void _recordOnset(double intervalSec) {
    if (intervalSec < 0.30 || intervalSec > 1.05) return;
    _recentIntervalsSec.add(intervalSec);
    if (_recentIntervalsSec.length > 8) {
      _recentIntervalsSec.removeAt(0);
    }
    final sorted = [..._recentIntervalsSec]..sort();
    final median = sorted[sorted.length ~/ 2];
    final bpm = (60.0 / median).clamp(64.0, 172.0);
    _estimatedBpm = lerpDouble(_estimatedBpm, bpm, 0.35) ?? bpm;
  }

  void _triggerBeat(double strength, RaveVibeMode mode) {
    _timeSinceLastOnsetSec = 0;
    _beatPhase = 0;
    _beatPulse = 1.0;
    _shockwave = 0.0;
    final hueJump = switch (mode) {
      RaveVibeMode.ambient => 8.0,
      RaveVibeMode.mildRave => 22.0 + strength * 26.0,
      RaveVibeMode.club => 42.0 + strength * 48.0,
    };
    _hueShift = (_hueShift + hueJump) % 360.0;
  }
}
