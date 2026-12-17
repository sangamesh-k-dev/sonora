import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum RaveVibeMode {
  ambient('Natural Ambient', 'Soft liquid album color waves'),
  mildRave('Mild DJ Rave', 'Music-synced screen glow, edge lights & drop blooms'),
  club('Party Glow', 'High-contrast stage light waves & energetic drops');

  const RaveVibeMode(this.label, this.subtitle);
  final String label;
  final String subtitle;
}

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('SharedPreferences must be overridden at startup');
});

class SettingsState {
  const SettingsState({
    this.dynamicPlaybackColor = true,
    this.customColorValue,
    this.vibeMode = RaveVibeMode.mildRave,
    this.preferLiveMic = false,
    this.bassHaptics = false,
    this.torchFlash = false,
  });

  final bool dynamicPlaybackColor;
  final int? customColorValue;
  final RaveVibeMode vibeMode;
  final bool preferLiveMic;
  final bool bassHaptics;
  final bool torchFlash;

  Color? get customAccentColor =>
      customColorValue != null ? Color(customColorValue!) : null;

  SettingsState copyWith({
    bool? dynamicPlaybackColor,
    int? customColorValue,
    bool clearCustomColor = false,
    RaveVibeMode? vibeMode,
    bool? preferLiveMic,
    bool? bassHaptics,
    bool? torchFlash,
  }) => SettingsState(
    dynamicPlaybackColor: dynamicPlaybackColor ?? this.dynamicPlaybackColor,
    customColorValue: clearCustomColor
        ? null
        : (customColorValue ?? this.customColorValue),
    vibeMode: vibeMode ?? this.vibeMode,
    preferLiveMic: preferLiveMic ?? this.preferLiveMic,
    bassHaptics: bassHaptics ?? this.bassHaptics,
    torchFlash: torchFlash ?? this.torchFlash,
  );
}

class SettingsNotifier extends StateNotifier<SettingsState> {
  SettingsNotifier(this._prefs)
    : super(
        SettingsState(
          dynamicPlaybackColor: _prefs.getBool(_dynamicColorKey) ?? true,
          customColorValue: _prefs.getInt(_customColorKey),
          vibeMode: RaveVibeMode.values.firstWhere(
            (v) => v.name == _prefs.getString(_vibeModeKey),
            orElse: () => RaveVibeMode.mildRave,
          ),
          preferLiveMic: _prefs.getBool(_liveMicKey) ?? false,
          bassHaptics: _prefs.getBool(_bassHapticsKey) ?? false,
          torchFlash: _prefs.getBool(_torchFlashKey) ?? false,
        ),
      );

  final SharedPreferences _prefs;
  static const _dynamicColorKey = 'sonora_dynamic_playback_color';
  static const _customColorKey = 'sonora_custom_accent_color';
  static const _vibeModeKey = 'sonora_rave_vibe_mode';
  static const _liveMicKey = 'sonora_prefer_live_mic';
  static const _bassHapticsKey = 'sonora_bass_haptics';
  static const _torchFlashKey = 'sonora_torch_flash';

  Future<void> setDynamicPlaybackColor(bool enabled) async {
    state = state.copyWith(dynamicPlaybackColor: enabled);
    await _prefs.setBool(_dynamicColorKey, enabled);
  }

  Future<void> setCustomAccentColor(Color? color) async {
    if (color == null) {
      state = state.copyWith(clearCustomColor: true);
      await _prefs.remove(_customColorKey);
    } else {
      final value = color.toARGB32();
      state = state.copyWith(customColorValue: value);
      await _prefs.setInt(_customColorKey, value);
    }
  }

  Future<void> setVibeMode(RaveVibeMode mode) async {
    state = state.copyWith(vibeMode: mode);
    await _prefs.setString(_vibeModeKey, mode.name);
  }

  Future<void> setPreferLiveMic(bool enabled) async {
    state = state.copyWith(preferLiveMic: enabled);
    await _prefs.setBool(_liveMicKey, enabled);
  }

  Future<void> setBassHaptics(bool enabled) async {
    state = state.copyWith(bassHaptics: enabled);
    await _prefs.setBool(_bassHapticsKey, enabled);
  }

  Future<void> setTorchFlash(bool enabled) async {
    state = state.copyWith(torchFlash: enabled);
    await _prefs.setBool(_torchFlashKey, enabled);
  }
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, SettingsState>(
  (ref) => SettingsNotifier(ref.watch(sharedPreferencesProvider)),
);

final dynamicArtworkColorProvider = StateProvider<Color?>((ref) => null);
