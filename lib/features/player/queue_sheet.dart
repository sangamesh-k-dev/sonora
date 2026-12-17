import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/formatters.dart';
import '../library/widgets/artwork_image.dart';
import 'player_provider.dart';

Future<void> showQueueSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _QueueSheet(),
  );
}

class _QueueSheet extends ConsumerWidget {
  const _QueueSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queueState =
        ref.watch(queueStateProvider).valueOrNull ??
        ref.watch(audioHandlerProvider).currentQueueState;
    final handler = ref.read(audioHandlerProvider);
    final tracks = queueState.tracks;
    final theme = Theme.of(context);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      builder: (ctx, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 12, 12),
            child: Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Up Next', style: theme.textTheme.titleLarge),
                    Text(
                      '${tracks.length} tracks in queue',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Toggle Shuffle',
                  onPressed: handler.toggleShuffle,
                  icon: Icon(
                    Icons.shuffle_rounded,
                    color: queueState.shuffleEnabled
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (tracks.isEmpty)
            const Expanded(
              child: Center(child: Text('Your queue is empty.')),
            )
          else
            Expanded(
              child: ReorderableListView.builder(
                scrollController: scrollController,
                itemCount: tracks.length,
                onReorder: handler.reorderQueue,
                itemBuilder: (context, index) {
                  final track = tracks[index];
                  final isCurrent = index == queueState.currentIndex;
                  return ListTile(
                    key: ValueKey('${track.id}_$index'),
                    selected: isCurrent,
                    selectedTileColor: theme.colorScheme.primary.withValues(
                      alpha: 0.14,
                    ),
                    onTap: () => handler.skipToQueueItem(index),
                    leading: ArtworkImage(
                      track: track,
                      size: 46,
                      borderRadius: 10,
                    ),
                    title: Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: isCurrent
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isCurrent ? theme.colorScheme.primary : null,
                      ),
                    ),
                    subtitle: Text(
                      '${track.artist} • ${formatDuration(track.duration)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => handler.removeFromQueue(index),
                        ),
                        ReorderableDragStartListener(
                          index: index,
                          child: const Icon(Icons.drag_handle_rounded),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
