import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../library_provider.dart';
import '../track_model.dart';

class ArtworkImage extends ConsumerWidget {
  const ArtworkImage({
    super.key,
    required this.track,
    this.size = 52,
    this.borderRadius = 10,
    this.iconSize = 22,
  });

  final Track? track;
  final double size;
  final double borderRadius;
  final double iconSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final radius = BorderRadius.circular(borderRadius);

    if (track == null) {
      return _PlaceholderArt(
        size: size,
        radius: radius,
        iconSize: iconSize,
      );
    }

    final artAsync = ref.watch(trackArtworkProvider(track!));
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: radius,
        child: SizedBox(
          width: size,
          height: size,
          child: artAsync.when(
            data: (Uint8List? bytes) {
              if (bytes == null || bytes.isEmpty) {
                return _PlaceholderArt(
                  size: size,
                  radius: radius,
                  iconSize: iconSize,
                );
              }
              return Image.memory(
                bytes,
                key: ValueKey('${track!.id}_${size.round()}'),
                width: size,
                height: size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => _PlaceholderArt(
                  size: size,
                  radius: radius,
                  iconSize: iconSize,
                ),
              );
            },
            loading: () => _PlaceholderArt(
              size: size,
              radius: radius,
              iconSize: iconSize,
            ),
            error: (_, _) => _PlaceholderArt(
              size: size,
              radius: radius,
              iconSize: iconSize,
            ),
          ),
        ),
      ),
    );
  }
}

class _PlaceholderArt extends StatelessWidget {
  const _PlaceholderArt({
    required this.size,
    required this.radius,
    required this.iconSize,
  });

  final double size;
  final BorderRadius radius;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: SonoraTheme.elevatedSurface,
        borderRadius: radius,
      ),
      child: Icon(
        Icons.music_note_rounded,
        size: iconSize,
        color: Colors.white.withValues(alpha: 0.45),
      ),
    );
  }
}
