import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

String formatDuration(Duration duration) {
  final totalSeconds = duration.inSeconds;
  if (totalSeconds <= 0) return '0:00';
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final secondsPadded = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    final minutesPadded = minutes.toString().padLeft(2, '0');
    return '$hours:$minutesPadded:$secondsPadded';
  }
  return '$minutes:$secondsPadded';
}

String formatBitrate(int? bitrate) {
  if (bitrate == null || bitrate <= 0) return '';
  final kbps = bitrate > 10000 ? (bitrate / 1000).round() : bitrate;
  return '$kbps kbps';
}

String extractFileFormat(String path) {
  final dotIndex = path.lastIndexOf('.');
  if (dotIndex == -1 || dotIndex == path.length - 1) return 'AUDIO';
  return path.substring(dotIndex + 1).toUpperCase();
}

String folderNameFromPath(String path) {
  final normalized = path.replaceAll('\\', '/');
  final segments = normalized.split('/').where((s) => s.isNotEmpty).toList();
  if (segments.length < 2) return 'Device Storage';
  return segments[segments.length - 2];
}

/// Extracts a vibrant, readable accent color from encoded image bytes
/// using a fast 16x16 downsample without external native dependencies.
Future<Color?> extractDominantColor(Uint8List bytes) async {
  final palette = await extractPaletteColors(bytes, count: 1);
  return palette.isEmpty ? null : palette.first;
}

/// Extracts up to [count] distinct, rich colors from album art bytes
/// for multi-color ambient lighting in the player.
Future<List<Color>> extractPaletteColors(
  Uint8List bytes, {
  int count = 4,
}) async {
  try {
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 16,
      targetHeight: 16,
    );
    final frame = await codec.getNextFrame();
    final byteData = await frame.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    frame.image.dispose();
    codec.dispose();
    if (byteData == null) return const [];

    final pixels = byteData.buffer.asUint8List();
    final candidates = <({double score, HSLColor hsl, Color color})>[];

    for (var i = 0; i + 3 < pixels.length; i += 4) {
      final a = pixels[i + 3];
      if (a < 180) continue;
      final r = pixels[i];
      final g = pixels[i + 1];
      final b = pixels[i + 2];
      final hsl = HSLColor.fromColor(Color.fromARGB(255, r, g, b));
      if (hsl.lightness < 0.14 || hsl.lightness > 0.88) continue;
      final tuned = hsl
          .withSaturation((hsl.saturation * 1.25).clamp(0.55, 0.94))
          .withLightness(hsl.lightness.clamp(0.38, 0.62));
      final score =
          hsl.saturation * 2.4 + (1.0 - (hsl.lightness - 0.50).abs());
      candidates.add((score: score, hsl: tuned, color: tuned.toColor()));
    }

    if (candidates.isEmpty) return const [];
    candidates.sort((a, b) => b.score.compareTo(a.score));

    final picked = <({HSLColor hsl, Color color})>[];
    for (final c in candidates) {
      final tooClose = picked.any((p) {
        final diff = (p.hsl.hue - c.hsl.hue).abs();
        final hueDist = diff > 180 ? 360 - diff : diff;
        return hueDist < 42;
      });
      if (!tooClose) {
        picked.add((hsl: c.hsl, color: c.color));
        if (picked.length >= count) break;
      }
    }

    // Pad with distinct complementary & triadic song-matched tones when monochrome
    final base = picked.first.hsl;
    const offsets = [52.0, 155.0, -68.0, 225.0];
    var offsetIdx = 0;
    while (picked.length < count && offsetIdx < offsets.length) {
      final shifted = base.withHue((base.hue + offsets[offsetIdx]) % 360);
      picked.add((hsl: shifted, color: shifted.toColor()));
      offsetIdx++;
    }

    return picked.map((e) => e.color).toList();
  } catch (e) {
    debugPrint('Palette extraction failed: $e');
    return const [];
  }
}
