import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

class TorchService {
  static const _channel = MethodChannel('com.sonora.sonora/torch');
  Timer? _offTimer;
  bool _isOn = false;
  bool? _supportsVariable;
  bool _checkingVariable = false;
  DateTime _lastSend = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastSentStep = -1;

  Future<bool> hasCameraAccess() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      return await Permission.camera.isGranted;
    } catch (_) {
      return false;
    }
  }

  Future<({bool granted, bool permanentlyDenied})>
  requestCameraAccessDetailed() async {
    if (kIsWeb || !Platform.isAndroid) {
      return (granted: false, permanentlyDenied: false);
    }
    try {
      if (await Permission.camera.isGranted) {
        await warmUp();
        return (granted: true, permanentlyDenied: false);
      }
      final res = await Permission.camera.request();
      if (res.isGranted) {
        await warmUp();
      }
      return (
        granted: res.isGranted,
        permanentlyDenied: res.isPermanentlyDenied,
      );
    } catch (_) {
      return (granted: false, permanentlyDenied: false);
    }
  }

  Future<void> warmUp() async {
    if (kIsWeb || !Platform.isAndroid || _supportsVariable != null || _checkingVariable) {
      return;
    }
    _checkingVariable = true;
    _supportsVariable = await _checkSupportsVariable();
    _checkingVariable = false;
  }

  Future<void> updateFromMusic({
    required double bass,
    required double beatPulse,
    required bool isBeatFrame,
    required bool isClubMode,
  }) async {
    if (kIsWeb || !Platform.isAndroid) return;
    if (_supportsVariable == null) {
      unawaited(warmUp());
    }

    if (_supportsVariable == true) {
      // Android 13+: turn completely OFF in quiet parts/between beats,
      // and ramp brightness crisply on fast-paced beats & drops.
      final rawLevel = (beatPulse * 0.78 + (bass > 0.30 ? bass * 0.45 : 0.0))
          .clamp(0.0, 1.0);
      final quantized =
          rawLevel < 0.24 ? 0 : (rawLevel * 10).round().clamp(1, 10);
      final now = DateTime.now();
      if (quantized == _lastSentStep &&
          now.difference(_lastSend).inMilliseconds < 95) {
        return;
      }
      if (now.difference(_lastSend).inMilliseconds < 40) return;
      _lastSend = now;
      _lastSentStep = quantized;
      await _setLevel(quantized / 10.0);
    } else if (isBeatFrame && (bass > 0.24 || beatPulse > 0.6)) {
      // Devices without variable torch brightness: fast-paced beat pulses
      await pulse(
        duration: Duration(milliseconds: isClubMode ? 55 : 42),
      );
    }
  }

  Future<bool> _checkSupportsVariable() async {
    try {
      return await _channel.invokeMethod<bool>('supportsVariableTorch') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> pulse({Duration duration = const Duration(milliseconds: 55)}) async {
    if (kIsWeb || !Platform.isAndroid) return;
    final now = DateTime.now();
    if (now.difference(_lastSend).inMilliseconds < 140) return;
    _lastSend = now;
    _offTimer?.cancel();
    await _setLevel(1.0);
    _offTimer = Timer(duration, () {
      _setLevel(0.0);
    });
  }

  Future<void> turnOff() async {
    _offTimer?.cancel();
    _offTimer = null;
    _lastSentStep = -1;
    if (_isOn) {
      await _setLevel(0.0);
    }
  }

  Future<void> _setLevel(double level) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      _isOn = level > 0.04;
      await _channel.invokeMethod<bool>('setTorchLevel', {'level': level});
    } catch (_) {}
  }

  void dispose() {
    turnOff();
  }
}
