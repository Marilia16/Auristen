import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/models.dart';
import '../playback/playback_controller.dart';
import 'playlist_page.dart';

enum _TrackAction { playNext, favorite, playlist, addToQueue, removeFromPlaylist }

/// Botão de três pontinhos de uma música: abre um menu curto com as ações
/// mais usadas, para a linha da lista não ficar cheia de botões.
///
/// Tocar em seguida, favoritar, adicionar à playlist e adicionar ao fim da
/// fila. Dentro de uma playlist, [onRemoveFromPlaylist] acrescenta a opção
/// de tirar a música dela.
class TrackActionsButton extends StatelessWidget {
  const TrackActionsButton({
    super.key,
    required this.track,
    required this.controller,
    required this.db,
    required this.onChanged,
    this.onRemoveFromPlaylist,
    this.iconSize = 24,
    this.padding = const EdgeInsets.all(8),
  });

  final MusicTrack track;
  final PlaybackController controller;
  final AuristenDatabase db;

  /// Chamado depois de uma ação que muda a biblioteca (favoritar, playlist),
  /// para a tela recarregar a lista.
  final Future<void> Function() onChanged;

  /// Quando informado, o menu ganha "Remover da playlist".
  final Future<void> Function()? onRemoveFromPlaylist;

  final double iconSize;
  final EdgeInsetsGeometry padding;

  PopupMenuItem<_TrackAction> _item(
    _TrackAction value,
    IconData icon,
    String label,
  ) {
    return PopupMenuItem<_TrackAction>(
      value: value,
      child: Row(
        children: [
          Icon(icon),
          const SizedBox(width: 12),
          Flexible(child: Text(label)),
        ],
      ),
    );
  }

  void _say(ScaffoldMessengerState? messenger, String message) {
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  Future<void> _onSelected(BuildContext context, _TrackAction action) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final title = track.displayTitle;
    switch (action) {
      case _TrackAction.playNext:
        final hadQueue = controller.queue.isNotEmpty;
        await controller.addToQueue([track], next: true);
        _say(
          messenger,
          hadQueue
              ? '“$title” toca em seguida.'
              : '“$title” foi para a fila.',
        );
      case _TrackAction.addToQueue:
        await controller.addToQueue([track]);
        _say(messenger, '“$title” foi para o fim da fila.');
      case _TrackAction.favorite:
        final wasFavorite = track.isFavorite;
        await controller.setFavorite(track.id, !wasFavorite);
        await onChanged();
        _say(
          messenger,
          wasFavorite ? 'Removida dos favoritos.' : 'Adicionada aos favoritos.',
        );
      case _TrackAction.playlist:
        await showAddToPlaylist(context, db, [track]);
        await onChanged();
      case _TrackAction.removeFromPlaylist:
        await onRemoveFromPlaylist?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_TrackAction>(
      tooltip: 'Mais opções',
      icon: const Icon(Icons.more_vert),
      iconSize: iconSize,
      padding: padding,
      onSelected: (action) => _onSelected(context, action),
      itemBuilder: (context) => [
        _item(_TrackAction.playNext, Icons.playlist_play, 'Tocar em seguida'),
        _item(
          _TrackAction.favorite,
          track.isFavorite ? Icons.favorite : Icons.favorite_border,
          track.isFavorite ? 'Remover dos favoritos' : 'Favoritar',
        ),
        _item(_TrackAction.playlist, Icons.playlist_add, 'Adicionar à playlist'),
        _item(
          _TrackAction.addToQueue,
          Icons.queue_music,
          'Adicionar ao fim da fila',
        ),
        if (onRemoveFromPlaylist != null)
          _item(
            _TrackAction.removeFromPlaylist,
            Icons.playlist_remove,
            'Remover da playlist',
          ),
      ],
    );
  }
}
