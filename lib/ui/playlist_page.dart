import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/models.dart';
import '../playback/playback_controller.dart';
import 'track_actions.dart';
import 'widgets.dart';

Future<String?> askPlaylistName(BuildContext context, {String? initial}) {
  final controller = TextEditingController(text: initial ?? '');
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(initial == null ? 'Nova playlist' : 'Renomear playlist'),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Nome',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (value) => Navigator.pop(context, value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: const Text('Salvar'),
        ),
      ],
    ),
  );
}

/// Bottom sheet to add tracks to an existing or new playlist.
Future<void> showAddToPlaylist(
  BuildContext context,
  AuristenDatabase db,
  List<MusicTrack> tracks,
) async {
  if (tracks.isEmpty) return;
  final playlists = await db.playlists();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                Text(
                  tracks.length == 1
                      ? 'Adicionar à playlist'
                      : 'Adicionar ${tracks.length} músicas',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
          ),
          for (final playlist in playlists)
            ListTile(
              leading: TrackCover(path: playlist.coverPath, size: 40),
              title: Text(playlist.name),
              subtitle: Text('${playlist.trackCount} músicas'),
              onTap: () async {
                await db.addToPlaylist(playlist.id, tracks.map((t) => t.id));
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Nova playlist'),
            onTap: () async {
              final name = await askPlaylistName(context);
              if (name == null || name.isEmpty) return;
              final id = await db.createPlaylist(name);
              await db.addToPlaylist(id, tracks.map((t) => t.id));
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
    ),
  );
}

/// Picks tracks from the library and appends them to a playlist.
Future<void> showAddTracksToPlaylist(
  BuildContext context,
  AuristenDatabase db,
  int playlistId,
) async {
  final library = await db.tracks();
  if (!context.mounted) return;
  if (library.isEmpty) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('A biblioteca está vazia.')));
    return;
  }
  final selected = <int>{};
  final added = await showDialog<int>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Adicionar músicas'),
        content: SizedBox(
          width: 420,
          height: 420,
          child: ListView.builder(
            itemCount: library.length,
            itemBuilder: (context, index) {
              final track = library[index];
              return CheckboxListTile(
                value: selected.contains(track.id),
                onChanged: (value) => setDialogState(() {
                  if (value == true) {
                    selected.add(track.id);
                  } else {
                    selected.remove(track.id);
                  }
                }),
                secondary: TrackCover(path: track.coverPath, size: 40),
                title: Text(
                  track.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  trackSubtitle(track),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: selected.isEmpty
                ? null
                : () => Navigator.pop(context, selected.length),
            child: Text('Adicionar (${selected.length})'),
          ),
        ],
      ),
    ),
  );
  if (added == null || selected.isEmpty) return;
  await db.addToPlaylist(playlistId, selected);
}

class PlaylistPage extends StatefulWidget {
  const PlaylistPage({
    super.key,
    required this.playlist,
    required this.db,
    required this.controller,
  });

  final Playlist playlist;
  final AuristenDatabase db;
  final PlaybackController controller;

  @override
  State<PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends State<PlaylistPage> {
  List<MusicTrack> _tracks = const [];
  late Playlist _playlist = widget.playlist;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final tracks = await widget.db.playlistTracks(_playlist.id);
    final playlists = await widget.db.playlists();
    final fresh = playlists.where((p) => p.id == _playlist.id).firstOrNull;
    if (!mounted) return;
    setState(() {
      _tracks = tracks;
      if (fresh != null) _playlist = fresh;
    });
  }

  Future<void> _play({int startIndex = 0}) async {
    if (_tracks.isEmpty) return;
    await widget.controller.setQueue(_tracks, startIndex: startIndex);
  }

  Future<void> _playShuffled() async {
    if (_tracks.isEmpty) return;
    await widget.controller.playShuffled(_tracks);
  }

  Future<void> _rename() async {
    final name = await askPlaylistName(context, initial: _playlist.name);
    if (name == null || name.isEmpty) return;
    await widget.db.renamePlaylist(_playlist.id, name);
    await _load();
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir playlist'),
        content: const Text(
          'A playlist será excluída. As músicas continuam na biblioteca e os '
          'arquivos não são apagados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.db.deletePlaylist(_playlist.id);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _changeCover() async {
    final withCovers = _tracks.where((track) {
      final path = track.coverPath;
      return path != null && File(path).existsSync();
    }).toList();
    if (withCovers.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nenhuma música da playlist tem capa.')),
      );
      return;
    }
    final chosen = await showModalBottomSheet<MusicTrack>(
      context: context,
      showDragHandle: true,
      builder: (context) => SizedBox(
        height: 360,
        child: GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
          ),
          itemCount: withCovers.length,
          itemBuilder: (context, index) => InkWell(
            onTap: () => Navigator.pop(context, withCovers[index]),
            child: TrackCover(
              path: withCovers[index].coverPath,
              size: 120,
              radius: 8,
            ),
          ),
        ),
      ),
    );
    if (chosen == null) return;
    await widget.db.setPlaylistCover(_playlist.id, chosen.coverPath);
    await _load();
  }

  Future<void> _showTrackMenu(MusicTrack track) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.play_arrow),
              title: const Text('Tocar a partir daqui'),
              onTap: () {
                Navigator.pop(context);
                _play(startIndex: _tracks.indexOf(track));
              },
            ),
            ListTile(
              leading: const Icon(Icons.queue_music),
              title: const Text('Adicionar à fila'),
              onTap: () {
                widget.controller.addToQueue([track]);
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_remove),
              title: const Text('Remover da playlist'),
              onTap: () async {
                await widget.db.removeFromPlaylist(_playlist.id, track.id);
                if (context.mounted) Navigator.pop(context);
                await _load();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_playlist.name),
        actions: [
          IconButton(
            tooltip: 'Renomear',
            icon: const Icon(Icons.edit_outlined),
            onPressed: _rename,
          ),
          IconButton(
            tooltip: 'Alterar capa',
            icon: const Icon(Icons.image_outlined),
            onPressed: _changeCover,
          ),
          IconButton(
            tooltip: 'Excluir playlist',
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'play') _play();
              if (value == 'shuffle') _playShuffled();
              if (value == 'add') {
                showAddTracksToPlaylist(context, widget.db, _playlist.id);
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'play', child: Text('Tocar tudo')),
              PopupMenuItem(
                value: 'shuffle',
                child: Text('Tocar em ordem aleatória'),
              ),
              PopupMenuItem(
                value: 'add',
                child: Text('Adicionar músicas da biblioteca'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: _tracks.isEmpty
          ? null
          : FloatingActionButton(
              tooltip: 'Tocar',
              onPressed: () => _play(),
              child: const Icon(Icons.play_arrow),
            ),
      body: _tracks.isEmpty
          ? EmptyState(
              icon: Icons.playlist_add,
              title: 'Playlist vazia',
              message: 'Adicione músicas pela biblioteca ou pelo menu acima.',
              actionLabel: 'Adicionar músicas',
              onAction: () async {
                await showAddTracksToPlaylist(context, widget.db, _playlist.id);
                await _load();
              },
            )
          : ReorderableListView.builder(
              header: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(
                  '${_tracks.length} músicas • segure para reordenar',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              itemCount: _tracks.length,
              onReorderItem: (oldIndex, newIndex) async {
                final ids = _tracks.map((track) => track.id).toList();
                final moved = ids.removeAt(oldIndex);
                ids.insert(newIndex, moved);
                await widget.db.reorderPlaylist(_playlist.id, ids);
                await _load();
              },
              itemBuilder: (context, index) {
                final track = _tracks[index];
                return ListTile(
                  key: ValueKey('playlist-${track.id}-$index'),
                  leading: TrackCover(path: track.coverPath, size: 44),
                  title: Text(
                    track.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    trackSubtitle(track),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => _play(startIndex: index),
                  onLongPress: () => _showTrackMenu(track),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(formatDuration(track.durationMs)),
                      TrackActionsButton(
                        track: track,
                        controller: widget.controller,
                        db: widget.db,
                        onChanged: _load,
                        onRemoveFromPlaylist: () async {
                          await widget.db.removeFromPlaylist(
                            _playlist.id,
                            track.id,
                          );
                          await _load();
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
