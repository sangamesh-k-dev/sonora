import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

class AudioEnergy {
  const AudioEnergy({
    this.bass = 0,
    this.mid = 0,
    this.treble = 0,
    this.overall = 0,
    this.spectrum = const [],
    this.isLive = false,
  });

  final double bass;
  final double mid;
  final double treble;
  final double overall;
  final List<double> spectrum;
  final bool isLive;

  static const zero = AudioEnergy();
}

class AudioEnergyService {
  static const _methodChannel = MethodChannel(
    'com.sonora.sonora/audio_visualizer',
  );
  static const _eventChannel = EventChannel(
    'com.sonora.sonora/audio_visualizer_stream',
  );

  final StreamController<AudioEnergy> _controller =
      StreamController<AudioEnergy>.broadcast();
  StreamSubscription<dynamic>? _nativeSub;
  bool _permissionRequestedThisSession = false;
  int? _activeSessionId;
  String _mode = 'auto'; // 'auto' or 'mic'

  Stream<AudioEnergy> get stream => _controller.stream;
  String get captureMode => _mode;

  Future<bool> hasLivePermission() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      return await Permission.microphone.isGranted;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestLivePermission({bool force = false}) async {
    final result = await requestLivePermissionDetailed(force: force);
    return result.granted;
  }

  Future<({bool granted, bool permanentlyDenied})> requestLivePermissionDetailed({
    bool force = false,
  }) async {
    if (kIsWeb || !Platform.isAndroid) {
      return (granted: false, permanentlyDenied: false);
    }
    try {
      if (await Permission.microphone.isGranted) {
        await startForSession(_activeSessionId ?? 0);
        return (granted: true, permanentlyDenied: false);
      }
      if (_permissionRequestedThisSession && !force) {
        return (granted: false, permanentlyDenied: false);
      }
      _permissionRequestedThisSession = true;
      final status = await Permission.microphone.request();
      if (status.isGranted) {
        await startForSession(_activeSessionId ?? 0);
      }
      return (
        granted: status.isGranted,
        permanentlyDenied: status.isPermanentlyDenied,
      );
    } catch (_) {
      return (granted: false, permanentlyDenied: false);
    }
  }

  Future<void> openVisualizerSettings() => openAppSettings();

  Future<void> setCaptureMode(String mode) async {
    _mode = mode;
    if (_activeSessionId != null) {
      await stop();
      await startForSession(_activeSessionId);
    }
  }

  Future<void> startForSession(int? sessionId) async {
    _activeSessionId = sessionId;
    if (kIsWeb || !Platform.isAndroid) {
      return;
    }
    try {
      if (!await Permission.microphone.isGranted) return;
      _nativeSub ??= _eventChannel.receiveBroadcastStream().listen(
        (event) {
          if (event is List && event.length >= 4) {
            final overall = (event[3] as num).toDouble().clamp(0.0, 1.0);
            final spec = event.length >= 20
                ? [
                    for (var i = 4; i < 20; i++)
                      (event[i] as num).toDouble().clamp(0.0, 1.0),
                  ]
                : const <double>[];
            _controller.add(
              AudioEnergy(
                bass: (event[0] as num).toDouble().clamp(0.0, 1.0),
                mid: (event[1] as num).toDouble().clamp(0.0, 1.0),
                treble: (event[2] as num).toDouble().clamp(0.0, 1.0),
                overall: overall,
                spectrum: spec,
                isLive: overall > 0.004,
              ),
            );
          }
        },
        onError: (_) {},
      );
      await _methodChannel.invokeMethod<bool>('start', {
        'sessionId': sessionId ?? 0,
        'mode': _mode,
      });
    } catch (e) {
      debugPrint('Visualizer start skipped: $e');
    }
  }

  Future<void> stop() async {
    _controller.add(AudioEnergy.zero);
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _methodChannel.invokeMethod<bool>('stop');
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stop();
    await _nativeSub?.cancel();
    await _controller.close();
  }
}
