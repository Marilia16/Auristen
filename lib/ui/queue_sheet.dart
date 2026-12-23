import 'package:material_ui/material_ui.dart';

import '../playback/playback_controller.dart';
import 'widgets.dart';

Future<void> showQueueSheet(
  BuildContext context,
  PlaybackController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SizedBox(
      height: MediaQuery.of(context).size.height * 0.72,
      child: QueueView(controller: controller),
    ),
  );
}

class QueueView extends StatelessWidget {
  const QueueView({super.key, required this.controller});

  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<void>(
      stream: controller.changes,
      builder: (context, _) {
        final queue = controller.queue;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
              child: Row(
                children: [
                  Text('Fila', style: theme.textTheme.titleLarge),
                  const Spacer(),
                  if (queue.isNotEmpty)
                    TextButton.icon(
                      onPressed: () async {
                        await controller.clearQueue();
                        if (context.mounted) Navigator.pop(context);
                      },
                      icon: const Icon(Icons.clear_all),
                      label: const Text('Limpar'),
                    ),
                ],
              ),
            ),
            if (queue.isEmpty)
              const Expanded(
                child: EmptyState(
                  icon: Icons.queue_music,
                  title: 'Fila vazia',
                  message: 'Escolha uma música na biblioteca para começar.',
                ),
              )
            else
              Expanded(
                child: ReorderableListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: queue.length,
                  onReorderItem: (oldIndex, newIndex) {
                    controller.moveQueueItem(oldIndex, newIndex);
                  },
                  itemBuilder: (context, index) {
                    final track = queue[index];
                    final isCurrent = index == controller.index;
                    return ListTile(
                      key: ValueKey('queue-${track.id}-$index'),
                      leading: TrackCover(path: track.coverPath, size: 44),
                      title: Text(
                        track.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: isCurrent
                            ? TextStyle(color: theme.colorScheme.primary)
                            : null,
                      ),
                      subtitle: Text(
                        track.displayArtist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: 'Remover da fila',
                        icon: const Icon(Icons.close),
                        onPressed: () => controller.removeFromQueue(index),
                      ),
                      onTap: () => controller.seek(Duration.zero),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
