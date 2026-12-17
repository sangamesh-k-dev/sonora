import 'dart:math' as math;

import 'package:flutter/material.dart';

class PlayingVisualizer extends StatefulWidget {
  const PlayingVisualizer({
    super.key,
    required this.isPlaying,
    required this.color,
    this.size = 20,
    this.barCount = 3,
  });

  final bool isPlaying;
  final Color color;
  final double size;
  final int barCount;

  @override
  State<PlayingVisualizer> createState() => _PlayingVisualizerState();
}

class _PlayingVisualizerState extends State<PlayingVisualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.isPlaying) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant PlayingVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isPlaying && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(widget.barCount, (index) {
              final phase = index * 1.3;
              final wave = widget.isPlaying
                  ? 0.28 +
                        0.72 *
                            (0.5 +
                                0.5 *
                                    math.sin(
                                      _controller.value * 2 * math.pi + phase,
                                    ))
                  : 0.3;
              return Container(
                width: (widget.size / (widget.barCount * 1.9)).clamp(2.5, 4.5),
                height: widget.size * wave,
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: BorderRadius.circular(4),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
