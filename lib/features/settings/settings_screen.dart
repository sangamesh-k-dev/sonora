import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../library/library_provider.dart';
import '../player/player_provider.dart';
import '../player/torch_service.dart';
import 'settings_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with WidgetsBindingObserver {
  bool _micGranted = false;
  bool _cameraGranted = false;

  static const _presetColors = <Color>[
    Color(0xFFF4F4F5), // Neutral
    Color(0xFF8B5CF6), // Violet
    Color(0xFF3B82F6), // Blue
    Color(0xFF06B6D4), // Cyan
    Color(0xFF10B981), // Emerald
    Color(0xFFF59E0B), // Amber
    Color(0xFFF43F5E), // Rose
    Color(0xFFEC4899), // Pink
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshMicPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshMicPermission();
    }
  }

  Future<void> _refreshMicPermission() async {
    final micOk = await ref
        .read(audioHandlerProvider)
        .audioEnergyService
        .hasLivePermission();
    final camOk = await TorchService().hasCameraAccess();
    if (mounted) {
      setState(() {
        _micGranted = micOk;
        _cameraGranted = camOk;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final libraryState = ref.watch(libraryProvider);
    final libraryNotifier = ref.read(libraryProvider.notifier);
    final permissionService = ref.read(mediaPermissionServiceProvider);
    final theme = Theme.of(context);

    final activeColor =
        settings.customAccentColor ?? SonoraTheme.defaultAccent;
    final hsl = HSLColor.fromColor(activeColor);
    final isDefaultWhite = settings.customAccentColor == null;
    final onAccent =
        ThemeData.estimateBrightnessForColor(activeColor) == Brightness.light
        ? Colors.black
        : Colors.white;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          // 1. Visual Library Studio Hero Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  activeColor.withValues(alpha: 0.20),
                  SonoraTheme.surface,
                ],
              ),
              border: Border.all(color: activeColor.withValues(alpha: 0.28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: activeColor,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        Icons.graphic_eq_rounded,
                        color: onAccent,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sonora Offline Studio',
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${libraryState.tracks.length} songs • ${libraryState.albums.length} albums',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: activeColor,
                          foregroundColor: onAccent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () async {
                          final count = await libraryNotifier
                              .importLocalFiles();
                          if (context.mounted && count > 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Imported $count track(s)'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Import Music'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: SonoraTheme.divider),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () async {
                          await libraryNotifier.refresh();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Library refreshed'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Rescan'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          const _GroupTitle(
            title: 'Player Vibe',
            subtitle: 'Choose how the screen light behaves with music',
          ),
          const SizedBox(height: 10),

          // 2. Visual 3-card Vibe Picker
          Row(
            children: [
              for (var i = 0; i < RaveVibeMode.values.length; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: i < RaveVibeMode.values.length - 1 ? 10 : 0,
                    ),
                    child: _VibeOptionCard(
                      mode: RaveVibeMode.values[i],
                      selected: settings.vibeMode == RaveVibeMode.values[i],
                      accent: activeColor,
                      onTap: () =>
                          notifier.setVibeMode(RaveVibeMode.values[i]),
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 14),

          // 3. 2x2 Tactile Quick-Toggle Tiles
          Row(
            children: [
              Expanded(
                child: _FeatureToggleTile(
                  icon: Icons.palette_outlined,
                  title: 'Song Colors',
                  subtitle: 'Auto from cover',
                  enabled: settings.dynamicPlaybackColor,
                  accent: activeColor,
                  onTap: () {
                    final next = !settings.dynamicPlaybackColor;
                    notifier.setDynamicPlaybackColor(next);
                    if (!next) {
                      ref.read(dynamicArtworkColorProvider.notifier).state =
                          null;
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _FeatureToggleTile(
                  icon: Icons.mic_none_rounded,
                  title: 'Live Mic Sync',
                  subtitle: 'Speakers & BT',
                  enabled: settings.preferLiveMic,
                  accent: activeColor,
                  onTap: () async {
                    final next = !settings.preferLiveMic;
                    await notifier.setPreferLiveMic(next);
                    final service = ref
                        .read(audioHandlerProvider)
                        .audioEnergyService;
                    if (next) {
                      await service.requestLivePermissionDetailed(force: true);
                      await _refreshMicPermission();
                    }
                    await service.setCaptureMode(next ? 'mic' : 'auto');
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _FeatureToggleTile(
                  icon: Icons.flashlight_on_outlined,
                  title: 'Back Flash',
                  subtitle: 'Beat LED sync',
                  enabled: settings.torchFlash,
                  accent: activeColor,
                  onTap: () async {
                    final next = !settings.torchFlash;
                    if (next) {
                      final torch = TorchService();
                      final res = await torch.requestCameraAccessDetailed();
                      await _refreshMicPermission();
                      if (!res.granted) {
                        if (res.permanentlyDenied) {
                          await ref
                              .read(audioHandlerProvider)
                              .audioEnergyService
                              .openVisualizerSettings();
                        }
                        return;
                      }
                      await torch.pulse(
                        duration: const Duration(milliseconds: 80),
                      );
                    }
                    await notifier.setTorchFlash(next);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _FeatureToggleTile(
                  icon: Icons.vibration_rounded,
                  title: 'Bass Haptics',
                  subtitle: 'Drop pulse',
                  enabled: settings.bassHaptics,
                  accent: activeColor,
                  onTap: () => notifier.setBassHaptics(!settings.bassHaptics),
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),
          Row(
            children: [
              const Expanded(
                child: _GroupTitle(
                  title: 'App Color',
                  subtitle: 'Pick any accent color for buttons and highlights',
                ),
              ),
              if (!isDefaultWhite)
                TextButton(
                  onPressed: () => notifier.setCustomAccentColor(null),
                  child: const Text('Reset'),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // 4. Clean Color Studio Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: SonoraTheme.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: SonoraTheme.divider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final color in _presetColors)
                      GestureDetector(
                        onTap: () => notifier.setCustomAccentColor(
                          color == SonoraTheme.defaultAccent ? null : color,
                        ),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: activeColor.toARGB32() == color.toARGB32()
                                  ? Colors.white
                                  : Colors.white24,
                              width: activeColor.toARGB32() == color.toARGB32()
                                  ? 2.5
                                  : 1,
                            ),
                          ),
                          child: activeColor.toARGB32() == color.toARGB32()
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 18,
                                  color:
                                      ThemeData.estimateBrightnessForColor(
                                            color,
                                          ) ==
                                          Brightness.light
                                      ? Colors.black
                                      : Colors.white,
                                )
                              : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                _SpectrumHueBar(
                  hue: hsl.hue,
                  onHueChanged: (newHue) {
                    final color = HSLColor.fromAHSL(
                      1.0,
                      newHue,
                      hsl.saturation < 0.4 ? 0.78 : hsl.saturation,
                      hsl.lightness < 0.35 || hsl.lightness > 0.75
                          ? 0.56
                          : hsl.lightness,
                    ).toColor();
                    notifier.setCustomAccentColor(color);
                  },
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text('Brightness', style: theme.textTheme.bodySmall),
                    Expanded(
                      child: Slider(
                        value: hsl.lightness.clamp(0.30, 0.78),
                        min: 0.30,
                        max: 0.78,
                        onChanged: (l) {
                          final color = HSLColor.fromAHSL(
                            1.0,
                            hsl.hue,
                            hsl.saturation < 0.3 ? 0.75 : hsl.saturation,
                            l,
                          ).toColor();
                          notifier.setCustomAccentColor(color);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
          const _GroupTitle(
            title: 'Permissions & Library',
            subtitle: 'Quick status and cleanup tools',
          ),
          const SizedBox(height: 10),

          // 5. Clean Pill Action Rows
          _ActionStatusRow(
            icon: Icons.graphic_eq_rounded,
            title: 'Audio & Mic Sync Access',
            subtitle: _micGranted
                ? 'Active — lights react to live sound'
                : 'Required for real-time beat sync',
            statusLabel: _micGranted ? 'Allowed' : 'Allow',
            isOk: _micGranted,
            accent: activeColor,
            onTap: () async {
              final service = ref.read(audioHandlerProvider).audioEnergyService;
              final result = await service.requestLivePermissionDetailed(
                force: true,
              );
              await _refreshMicPermission();
              if (!result.granted && result.permanentlyDenied) {
                await service.openVisualizerSettings();
              }
            },
          ),
          const SizedBox(height: 10),
          _ActionStatusRow(
            icon: Icons.flashlight_on_outlined,
            title: 'Back Camera Flash Access',
            subtitle: _cameraGranted
                ? 'Ready — rear LED can flash to beats'
                : 'Needed for Back Flash beat sync',
            statusLabel: _cameraGranted ? 'Allowed' : 'Allow',
            isOk: _cameraGranted,
            accent: activeColor,
            onTap: () async {
              final torch = TorchService();
              final res = await torch.requestCameraAccessDetailed();
              await _refreshMicPermission();
              if (!res.granted && res.permanentlyDenied) {
                await ref
                    .read(audioHandlerProvider)
                    .audioEnergyService
                    .openVisualizerSettings();
              } else if (res.granted) {
                await torch.pulse(duration: const Duration(milliseconds: 80));
              }
            },
          ),
          const SizedBox(height: 10),
          _ActionStatusRow(
            icon: Icons.folder_copy_outlined,
            title: 'Music Storage Access',
            subtitle: libraryState.hasPermission
                ? 'Scanning local songs automatically'
                : 'Needed to scan device music folders',
            statusLabel: libraryState.hasPermission ? 'Allowed' : 'Allow',
            isOk: libraryState.hasPermission,
            accent: activeColor,
            onTap: () async {
              final granted = await libraryNotifier
                  .requestPermissionAndScan();
              if (!granted) {
                await permissionService.openSystemSettings();
              }
            },
          ),
          const SizedBox(height: 10),
          _ActionStatusRow(
            icon: Icons.restore_rounded,
            title: 'Restore Hidden Songs',
            subtitle: 'Bring back device songs removed from Sonora',
            statusLabel: 'Restore',
            isOk: false,
            accent: activeColor,
            onTap: () async {
              await libraryNotifier.restoreHiddenTracks();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Removed device tracks restored'),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleLarge),
          const SizedBox(height: 2),
          Text(subtitle, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _VibeOptionCard extends StatelessWidget {
  const _VibeOptionCard({
    required this.mode,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final RaveVibeMode mode;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  IconData get _icon => switch (mode) {
    RaveVibeMode.ambient => Icons.water_drop_outlined,
    RaveVibeMode.mildRave => Icons.auto_awesome_rounded,
    RaveVibeMode.club => Icons.bolt_rounded,
  };

  String get _shortLabel => switch (mode) {
    RaveVibeMode.ambient => 'Ambient',
    RaveVibeMode.mildRave => 'Mild Rave',
    RaveVibeMode.club => 'Party',
  };

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: selected
              ? accent.withValues(alpha: 0.16)
              : SonoraTheme.surface,
          border: Border.all(
            color: selected ? accent : SonoraTheme.divider,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(
              _icon,
              size: 24,
              color: selected ? accent : Colors.white60,
            ),
            const SizedBox(height: 8),
            Text(
              _shortLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? Colors.white : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureToggleTile extends StatelessWidget {
  const _FeatureToggleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: enabled
              ? accent.withValues(alpha: 0.14)
              : SonoraTheme.surface,
          border: Border.all(
            color: enabled ? accent.withValues(alpha: 0.7) : SonoraTheme.divider,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: enabled ? accent : Colors.white60,
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: enabled
                        ? accent.withValues(alpha: 0.22)
                        : Colors.white10,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    enabled ? 'ON' : 'OFF',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: enabled ? accent : Colors.white54,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(fontSize: 14),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionStatusRow extends StatelessWidget {
  const _ActionStatusRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.statusLabel,
    required this.isOk,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String statusLabel;
  final bool isOk;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pillColor = isOk ? const Color(0xFF22C55E) : accent;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: SonoraTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: SonoraTheme.divider),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: SonoraTheme.elevatedSurface,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 20, color: Colors.white70),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: pillColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                statusLabel,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: pillColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpectrumHueBar extends StatelessWidget {
  const _SpectrumHueBar({
    required this.hue,
    required this.onHueChanged,
  });

  final double hue;
  final ValueChanged<double> onHueChanged;

  void _updateFromLocalX(double dx, double width) {
    if (width <= 0) return;
    final ratio = (dx / width).clamp(0.0, 1.0);
    onHueChanged(ratio * 360.0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final thumbX = ((hue / 360.0).clamp(0.0, 1.0)) * (width - 20);
        return GestureDetector(
          onHorizontalDragDown: (d) =>
              _updateFromLocalX(d.localPosition.dx, width),
          onHorizontalDragUpdate: (d) =>
              _updateFromLocalX(d.localPosition.dx, width),
          onTapDown: (d) => _updateFromLocalX(d.localPosition.dx, width),
          child: SizedBox(
            height: 30,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: 16,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFFFF0000),
                        Color(0xFFFFFF00),
                        Color(0xFF00FF00),
                        Color(0xFF00FFFF),
                        Color(0xFF0000FF),
                        Color(0xFFFF00FF),
                        Color(0xFFFF0000),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: thumbX,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: HSLColor.fromAHSL(1, hue, 0.85, 0.55).toColor(),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
