import 'package:material_ui/material_ui.dart';

import '../core/app_settings.dart';
import '../data/database.dart';
import '../data/models.dart';
import '../library/folder_picker.dart';
import '../library/scanner.dart';
import '../playback/playback_controller.dart';
import 'library_filter.dart';
import 'player_screen.dart';
import 'playlist_page.dart';
import 'retrospective_page.dart';
import 'settings_page.dart';
import 'track_actions.dart';
import 'widgets.dart';

enum LibraryTab { tracks, artists, playlists, favorites }

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.db,
    required this.scanner,
    required this.settings,
    required this.controller,
    this.audioWarning,
  });

  final AuristenDatabase db;
  final LibraryScanner scanner;
  final AppSettings settings;
  final PlaybackController controller;

  /// Shown when the Linux audio backend could not start (missing libmpv), so
  /// the library still opens instead of the app dying on launch.
  final String? audioWarning;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  LibraryTab _tab = LibraryTab.tracks;
  List<MusicTrack> _tracks = const [];
  List<MusicTrack> _favorites = const [];
  List<LibraryGroup> _artists = const [];
  List<Playlist> _playlists = const [];
  List<MusicFolder> _folders = const [];
  ScanProgress? _progress;
  bool _loading = true;
  String? _scanError;
  late String? _audioWarning = widget.audioWarning;
  DateTime _lastReloadAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _reloadPending = false;

  @override
  void initState() {
    super.initState();
    widget.settings.load();
    widget.settings.addListener(_onSettings);
    widget.controller.changes.listen((_) {
      if (mounted) setState(() {});
    });
    // Favoritar pelo player (ou por qualquer lugar) recarrega as listas.
    widget.controller.favoriteChanges.listen((_) {
      if (mounted) _reload();
    });
    _reload();
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoScan());
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onSettings);
    super.dispose();
  }

  void _onSettings() => setState(() {});

  void _onScanProgress(ScanProgress progress) {
    if (!mounted) return;
    setState(() => _progress = progress);
    if (progress.added + progress.updated > 0) _reloadSoon();
  }

  /// Refreshes the lists while scanning, at most twice per second, so tracks
  /// appear as they are imported instead of only when the whole folder ends.
  void _reloadSoon() {
    if (_reloadPending) return;
    _reloadPending = true;
    final since = DateTime.now().difference(_lastReloadAt);
    final wait = const Duration(milliseconds: 500) - since;
    Future<void>.delayed(wait.isNegative ? Duration.zero : wait, () async {
      _reloadPending = false;
      _lastReloadAt = DateTime.now();
      if (mounted) await _reload();
    });
  }

  Future<void> _autoScan() => _runScan();

  Future<void> _rescan() => _runScan(announce: true);

  /// Runs one scan and always leaves the UI in a usable state, even when the
  /// scan or the database read fails: the error is shown instead of a banner
  /// that never ends.
  Future<void> _runScan({bool announce = false}) async {
    if (widget.scanner.isRunning) return;
    if (mounted) setState(() => _scanError = null);

    Object? failure;
    try {
      await widget.scanner.scanAll(onProgress: _onScanProgress);
    } catch (error, stack) {
      failure = error;
      debugPrint('Falha na varredura: $error\n$stack');
    }

    await _reload();
    if (!mounted) return;
    setState(() {
      _progress = null;
      if (failure != null) {
        _scanError = 'A varredura parou: ${_short(failure.toString())}';
      }
    });

    if (announce && mounted) {
      final count = _tracks.length;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Biblioteca atualizada: $count músicas.')),
      );
    }
  }

  static String _short(String text) =>
      text.length > 160 ? '${text.substring(0, 160)}...' : text;

  Future<void> _reload() async {
    try {
      final results = await Future.wait([
        widget.db.tracks(),
        widget.db.artists(),
        widget.db.playlists(),
        widget.db.folders(),
        widget.db.tracks(favoritesOnly: true),
      ]);
      if (!mounted) return;
      setState(() {
        _tracks = results[0] as List<MusicTrack>;
        _artists = results[1] as List<LibraryGroup>;
        _playlists = results[2] as List<Playlist>;
        _folders = results[3] as List<MusicFolder>;
        _favorites = results[4] as List<MusicTrack>;
        _loading = false;
      });
    } catch (error, stack) {
      debugPrint('Falha ao ler a biblioteca: $error\n$stack');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _scanError ??= 'Não foi possível ler a biblioteca: ${_short('$error')}';
      });
    }
  }

  Future<void> _addFolder() async {
    final added = await pickAndAddFolder(context, widget.db);
    if (!added) return;
    await _reload();
    await _rescan();
  }

  Future<void> _playTracks(
    List<MusicTrack> tracks, {
    int startIndex = 0,
    bool shuffle = false,
  }) async {
    if (tracks.isEmpty) return;
    if (shuffle) {
      await widget.controller.playShuffled(tracks);
    } else {
      await widget.controller.setQueue(tracks, startIndex: startIndex);
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          controller: widget.controller,
          settings: widget.settings,
          db: widget.db,
        ),
      ),
    );
  }

  Future<void> _openPlayer() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          controller: widget.controller,
          settings: widget.settings,
          db: widget.db,
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsPage(
          db: widget.db,
          scanner: widget.scanner,
          settings: widget.settings,
        ),
      ),
    );
    await _reload();
  }

  Future<void> _trackMenu(
    MusicTrack track,
    List<MusicTrack> contextTracks,
  ) async {
    final pageContext = context;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: TrackCover(path: track.coverPath, size: 48),
              title: Text(track.displayTitle),
              subtitle: Text(trackSubtitle(track)),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.play_arrow),
              title: const Text('Tocar agora'),
              onTap: () {
                Navigator.pop(context);
                _playTracks(
                  contextTracks,
                  startIndex: contextTracks.indexOf(track),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.queue_music),
              title: const Text('Adicionar à fila'),
              onTap: () async {
                await widget.controller.addToQueue([track]);
                if (context.mounted) Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_play),
              title: const Text('Tocar em seguida'),
              onTap: () async {
                await widget.controller.addToQueue([track], next: true);
                if (context.mounted) Navigator.pop(context);
              },
            ),
            ListTile(
              leading: Icon(
                track.isFavorite ? Icons.favorite : Icons.favorite_border,
              ),
              title: Text(
                track.isFavorite ? 'Remover dos favoritos' : 'Favoritar',
              ),
              onTap: () async {
                await widget.controller.setFavorite(
                  track.id,
                  !track.isFavorite,
                );
                if (context.mounted) Navigator.pop(context);
                await _reload();
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add),
              title: const Text('Adicionar à playlist'),
              onTap: () async {
                Navigator.pop(context);
                await showAddToPlaylist(pageContext, widget.db, [track]);
                await _reload();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final scanning = _progress?.running == true;
    if (_tab == LibraryTab.tracks && _tracks.isEmpty && scanning) {
      return _ScanningPlaceholder(progress: _progress!);
    }
    final grid = widget.settings.gridView;
    switch (_tab) {
      case LibraryTab.tracks:
        return FilterableLibrary<MusicTrack>(
          key: const ValueKey('library-tracks'),
          items: _tracks,
          nameOf: (track) => track.displayTitle,
          searchFieldsOf: (track) => [
            track.displayTitle,
            track.displayArtist,
            track.displayAlbum,
          ],
          searchHint: 'Buscar música, artista ou álbum',
          builder: (context, visible) => _TrackList(
            tracks: visible,
            emptyTitle: 'Sua biblioteca está vazia',
            emptyMessage: _folders.isEmpty
                ? 'Adicione uma pasta com seus arquivos de áudio. O Auristen só lê '
                      'os arquivos: nada é movido, alterado ou enviado para a internet.'
                : 'Toque em reescanear para procurar músicas na pasta adicionada.',
            emptyAction: _folders.isEmpty ? 'Adicionar pasta' : 'Reescanear',
            onEmptyAction: _folders.isEmpty ? _addFolder : _rescan,
            grid: grid,
            // A fila é sempre a biblioteca inteira, começando na música
            // tocada: buscar/filtrar só ajuda a achar a música, não limita
            // o que toca depois dela.
            onPlay: (track) =>
                _playTracks(_tracks, startIndex: _tracks.indexOf(track)),
            onMenu: (track) => _trackMenu(track, _tracks),
            controller: widget.controller,
            db: widget.db,
            onChanged: _reload,
          ),
        );
      case LibraryTab.favorites:
        return _TrackList(
          tracks: _favorites,
          emptyTitle: 'Nenhuma favorita ainda',
          emptyMessage:
              'Toque nos três pontinhos de uma música e escolha Favoritar.',
          grid: grid,
          onPlay: (track) =>
              _playTracks(_favorites, startIndex: _favorites.indexOf(track)),
          onMenu: (track) => _trackMenu(track, _favorites),
          controller: widget.controller,
          db: widget.db,
          onChanged: _reload,
        );
      case LibraryTab.artists:
        return FilterableLibrary<LibraryGroup>(
          key: const ValueKey('library-artists'),
          items: _artists,
          nameOf: (group) => group.displayName,
          searchFieldsOf: (group) => [group.displayName],
          searchHint: 'Buscar artista',
          builder: (context, visible) => _GroupList(
            groups: visible,
            grid: grid,
            icon: Icons.person_outline,
            emptyTitle: 'Nenhum artista',
            emptyMessage: 'Os artistas vêm das tags dos seus arquivos.',
            onOpen: (group) async {
              final tracks = await widget.db.byArtist(group.name);
              if (!mounted) return;
              await _openCollection(group.displayName, 'Artista', tracks);
            },
          ),
        );
      case LibraryTab.playlists:
        return _PlaylistList(
          playlists: _playlists,
          onCreate: () async {
            final name = await askPlaylistName(context);
            if (name == null || name.isEmpty) return;
            await widget.db.createPlaylist(name);
            await _reload();
          },
          onOpen: (playlist) async {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PlaylistPage(
                  playlist: playlist,
                  db: widget.db,
                  controller: widget.controller,
                ),
              ),
            );
            await _reload();
          },
        );
    }
  }

  Future<void> _openCollection(
    String title,
    String? subtitle,
    List<MusicTrack> tracks,
  ) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CollectionPage(
          title: title,
          subtitle: subtitle,
          tracks: tracks,
          db: widget.db,
          settings: widget.settings,
          controller: widget.controller,
          onChanged: _reload,
        ),
      ),
    );
    await _reload();
  }

  Widget _shuffleButton(List<MusicTrack> tracks) {
    return FloatingActionButton.extended(
      heroTag: null,
      tooltip: 'Tocar tudo em ordem aleatória',
      onPressed: () => _playTracks(tracks, shuffle: true),
      icon: const Icon(Icons.shuffle),
      label: const Text('Aleatório'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    final canToggleView = _tab != LibraryTab.playlists;
    return Scaffold(
      appBar: AppBar(
        title: Text(switch (_tab) {
          LibraryTab.tracks => 'Auristen',
          LibraryTab.artists => 'Artistas',
          LibraryTab.playlists => 'Playlists',
          LibraryTab.favorites => 'Favoritas',
        }),
        actions: [
          if (canToggleView)
            IconButton(
              tooltip: widget.settings.gridView
                  ? 'Ver em lista'
                  : 'Ver em grade',
              icon: Icon(
                widget.settings.gridView ? Icons.view_list : Icons.grid_view,
              ),
              onPressed: () =>
                  widget.settings.setGridView(!widget.settings.gridView),
            ),
          IconButton(
            tooltip: 'Reescanear',
            onPressed: progress?.running == true ? null : _rescan,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Retrospectiva',
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RetrospectivePage(db: widget.db),
                ),
              );
            },
            icon: const Icon(Icons.insights_outlined),
          ),
          IconButton(
            tooltip: 'Configurações',
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      floatingActionButton: switch (_tab) {
        LibraryTab.tracks when _tracks.isNotEmpty => _shuffleButton(_tracks),
        LibraryTab.favorites when _favorites.isNotEmpty =>
          _shuffleButton(_favorites),
        _ => null,
      },
      body: Column(
        children: [
          if (_audioWarning != null)
            _ScanErrorBanner(
              message: _audioWarning!,
              onDismiss: () => setState(() => _audioWarning = null),
            ),
          if (_scanError != null)
            _ScanErrorBanner(
              message: _scanError!,
              onRetry: _rescan,
              onDismiss: () => setState(() => _scanError = null),
            ),
          if (progress != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: progress.filesFound == 0 ? null : progress.fraction,
                    minHeight: 4,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          progress.label,
                          style: Theme.of(context).textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (progress.added + progress.updated > 0)
                        Text(
                          '+${progress.added + progress.updated}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          Expanded(child: _tabBody()),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.controller.current != null)
            MiniPlayer(controller: widget.controller, onOpen: _openPlayer),
          NavigationBar(
            selectedIndex: _tab.index,
            height: 68,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            onDestinationSelected: (index) {
              setState(() => _tab = LibraryTab.values[index]);
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.music_note_outlined),
                selectedIcon: Icon(Icons.music_note),
                label: 'Músicas',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Artistas',
              ),
              NavigationDestination(
                icon: Icon(Icons.queue_music_outlined),
                selectedIcon: Icon(Icons.queue_music),
                label: 'Playlists',
              ),
              NavigationDestination(
                icon: Icon(Icons.favorite_border),
                selectedIcon: Icon(Icons.favorite),
                label: 'Favoritas',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, required this.controller, required this.onOpen});

  final PlaybackController controller;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final track = controller.current;
    if (track == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final duration = track.durationMs;
    final progress = duration == null || duration <= 0
        ? 0.0
        : (controller.position.inMilliseconds / duration).clamp(0.0, 1.0);
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(value: progress, minHeight: 2),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
              child: Row(
                children: [
                  TrackCover(path: track.coverPath, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                        Text(
                          track.displayArtist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: controller.playing ? 'Pausar' : 'Tocar',
                    icon: Icon(
                      controller.playing ? Icons.pause : Icons.play_arrow,
                    ),
                    onPressed: controller.togglePlay,
                  ),
                  IconButton(
                    tooltip: 'Próxima',
                    icon: const Icon(Icons.skip_next),
                    onPressed: controller.hasNext ? controller.next : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrackList extends StatelessWidget {
  const _TrackList({
    required this.tracks,
    required this.grid,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.onPlay,
    required this.onMenu,
    required this.controller,
    required this.db,
    required this.onChanged,
    this.emptyAction,
    this.onEmptyAction,
  });

  final List<MusicTrack> tracks;
  final bool grid;
  final String emptyTitle;
  final String emptyMessage;
  final String? emptyAction;
  final VoidCallback? onEmptyAction;
  final ValueChanged<MusicTrack> onPlay;
  final ValueChanged<MusicTrack> onMenu;
  final PlaybackController controller;
  final AuristenDatabase db;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) {
      return EmptyState(
        icon: Icons.library_music_outlined,
        title: emptyTitle,
        message: emptyMessage,
        actionLabel: emptyAction,
        onAction: onEmptyAction,
      );
    }
    if (grid) {
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 190,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.78,
        ),
        itemCount: tracks.length,
        itemBuilder: (context, index) {
          final track = tracks[index];
          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => onPlay(track),
            onLongPress: () => onMenu(track),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => TrackCover(
                      path: track.coverPath,
                      size: constraints.maxWidth,
                      radius: 10,
                      cacheWidth: 360,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        track.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    if (track.isFavorite)
                      Icon(
                        Icons.star,
                        size: 14,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    SizedBox(
                      width: 32,
                      height: 32,
                      child: TrackActionsButton(
                        track: track,
                        controller: controller,
                        db: db,
                        onChanged: onChanged,
                        iconSize: 20,
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
                Text(
                  track.displayArtist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          );
        },
      );
    }
    return ListView.builder(
      itemCount: tracks.length,
      itemBuilder: (context, index) {
        final track = tracks[index];
        return ListTile(
          leading: TrackCover(path: track.coverPath, size: 48),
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
          onTap: () => onPlay(track),
          onLongPress: () => onMenu(track),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (track.isFavorite)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(
                    Icons.star,
                    size: 16,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              Text(formatDuration(track.durationMs)),
              TrackActionsButton(
                track: track,
                controller: controller,
                db: db,
                onChanged: onChanged,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GroupList extends StatelessWidget {
  const _GroupList({
    required this.groups,
    required this.grid,
    required this.icon,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.onOpen,
  });

  final List<LibraryGroup> groups;
  final bool grid;
  final IconData icon;
  final String emptyTitle;
  final String emptyMessage;
  final ValueChanged<LibraryGroup> onOpen;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) {
      return EmptyState(icon: icon, title: emptyTitle, message: emptyMessage);
    }
    if (grid) {
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 190,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.78,
        ),
        itemCount: groups.length,
        itemBuilder: (context, index) {
          final group = groups[index];
          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => onOpen(group),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => TrackCover(
                      path: group.coverPath,
                      size: constraints.maxWidth,
                      radius: 10,
                      cacheWidth: 360,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  group.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${group.trackCount} músicas',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          );
        },
      );
    }
    return ListView.builder(
      itemCount: groups.length,
      itemBuilder: (context, index) {
        final group = groups[index];
        return ListTile(
          leading: TrackCover(path: group.coverPath, size: 48),
          title: Text(
            group.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            group.subtitle == null || group.subtitle!.isEmpty
                ? '${group.trackCount} músicas'
                : '${group.subtitle} • ${group.trackCount} músicas',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => onOpen(group),
        );
      },
    );
  }
}

class _PlaylistList extends StatelessWidget {
  const _PlaylistList({
    required this.playlists,
    required this.onCreate,
    required this.onOpen,
  });

  final List<Playlist> playlists;
  final VoidCallback onCreate;
  final ValueChanged<Playlist> onOpen;

  @override
  Widget build(BuildContext context) {
    if (playlists.isEmpty) {
      return EmptyState(
        icon: Icons.queue_music,
        title: 'Nenhuma playlist',
        message: 'Crie uma playlist e adicione músicas da biblioteca.',
        actionLabel: 'Criar playlist',
        onAction: onCreate,
      );
    }
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: const Text('Nova playlist'),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: playlists.length,
            itemBuilder: (context, index) {
              final playlist = playlists[index];
              return ListTile(
                leading: TrackCover(path: playlist.coverPath, size: 48),
                title: Text(
                  playlist.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text('${playlist.trackCount} músicas'),
                onTap: () => onOpen(playlist),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Album / artist / genre contents.
class CollectionPage extends StatefulWidget {
  const CollectionPage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.tracks,
    required this.db,
    required this.settings,
    required this.controller,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;
  final List<MusicTrack> tracks;
  final AuristenDatabase db;
  final AppSettings settings;
  final PlaybackController controller;
  final Future<void> Function() onChanged;

  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  late List<MusicTrack> _tracks = widget.tracks;

  Future<void> _play({int startIndex = 0, bool shuffle = false}) async {
    if (_tracks.isEmpty) return;
    if (shuffle) {
      await widget.controller.playShuffled(_tracks);
    } else {
      await widget.controller.setQueue(_tracks, startIndex: startIndex);
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          controller: widget.controller,
          settings: widget.settings,
          db: widget.db,
        ),
      ),
    );
  }

  /// A favorite or playlist change made from a row: updates the library
  /// behind this page and the stars shown here.
  Future<void> _changed() async {
    await widget.onChanged();
    final favorites = await widget.db.tracks(favoritesOnly: true);
    if (!mounted) return;
    final ids = {for (final track in favorites) track.id};
    setState(() {
      _tracks = [
        for (final track in _tracks)
          track.copyWith(isFavorite: ids.contains(track.id)),
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final tracks = _tracks;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (tracks.isNotEmpty)
            IconButton(
              tooltip: 'Tocar em ordem aleatória',
              icon: const Icon(Icons.shuffle),
              onPressed: () => _play(shuffle: true),
            ),
        ],
      ),
      floatingActionButton: tracks.isEmpty
          ? null
          : FloatingActionButton(
              tooltip: 'Tocar tudo',
              onPressed: _play,
              child: const Icon(Icons.play_arrow),
            ),
      body: tracks.isEmpty
          ? const EmptyState(
              icon: Icons.music_off,
              title: 'Nada aqui',
              message: 'As músicas desta seleção não estão mais na biblioteca.',
            )
          : ListView.builder(
              itemCount: tracks.length,
              itemBuilder: (context, index) {
                final track = tracks[index];
                return ListTile(
                  leading: TrackCover(path: track.coverPath, size: 48),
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
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (track.isFavorite)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(
                            Icons.star,
                            size: 16,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      Text(formatDuration(track.durationMs)),
                      TrackActionsButton(
                        track: track,
                        controller: widget.controller,
                        db: widget.db,
                        onChanged: _changed,
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

/// Shown instead of the empty state while the first scan is running, so the
/// library does not look empty (or frozen) during the import.
class _ScanningPlaceholder extends StatelessWidget {
  const _ScanningPlaceholder({required this.progress});

  final ScanProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const SizedBox(height: 20),
            Text('Varrendo sua biblioteca', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              progress.filesFound == 0
                  ? 'Procurando arquivos de áudio...'
                  : '${progress.processed} de ${progress.filesFound} arquivos',
              style: muted,
              textAlign: TextAlign.center,
            ),
            if (progress.currentFile != null) ...[
              const SizedBox(height: 4),
              Text(
                progress.currentFile!,
                style: muted,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'As músicas aparecem aqui durante a leitura.',
              style: muted,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Error card shown when a scan or a library read fails. Without it the old
/// progress bar stayed on screen forever and looked like a frozen scan.
class _ScanErrorBanner extends StatelessWidget {
  const _ScanErrorBanner({
    required this.message,
    required this.onDismiss,
    this.onRetry,
  });

  final String message;
  final VoidCallback onDismiss;

  /// Only scan failures can be retried; setup warnings have no retry action.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Material(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
          child: Row(
            children: [
              Icon(
                Icons.error_outline,
                size: 20,
                color: colors.onErrorContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: colors.onErrorContainer,
                    fontSize: 13,
                  ),
                ),
              ),
              if (onRetry != null)
                TextButton(
                  onPressed: onRetry,
                  child: const Text('Tentar de novo'),
                ),
              IconButton(
                tooltip: 'Fechar aviso',
                onPressed: onDismiss,
                icon: Icon(
                  Icons.close,
                  size: 18,
                  color: colors.onErrorContainer,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
