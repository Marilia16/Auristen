import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/app_settings.dart';
import '../data/models.dart';
import '../lyrics/lrc.dart';
import '../lyrics/lrclib_client.dart';
import '../lyrics/lyrics_service.dart';
import '../playback/playback_controller.dart';
import 'widgets.dart';

Future<void> showLyricsSheet(
  BuildContext context, {
  required MusicTrack track,
  required LyricsService service,
  required PlaybackController controller,
  required AppSettings settings,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SizedBox(
      height: MediaQuery.of(context).size.height * 0.9,
      child: LyricsView(
        track: track,
        service: service,
        controller: controller,
        settings: settings,
      ),
    ),
  );
}

/// Lyrics integrated with the player: synced LRC lines follow the position
/// stream, plain lyrics scroll normally.
class LyricsView extends StatefulWidget {
  const LyricsView({
    super.key,
    required this.track,
    required this.service,
    required this.controller,
    required this.settings,
  });

  final MusicTrack track;
  final LyricsService service;
  final PlaybackController controller;
  final AppSettings settings;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  LyricRecord? _lyrics;
  LrcDocument? _lrc;
  bool _loading = true;
  String? _message;
  int _currentLine = -1;
  StreamSubscription<void>? _positionSubscription;
  final ScrollController _scroll = ScrollController();
  final Map<int, GlobalKey> _keys = {};

  @override
  void initState() {
    super.initState();
    _load();
    _positionSubscription = widget.controller.changes.listen(
      (_) => _onPositionChanged(),
    );
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceNetwork = false}) async {
    setState(() {
      _loading = true;
      _message = null;
    });
    final result = forceNetwork
        ? await widget.service.fetchFromNetwork(widget.track)
        : await widget.service.resolve(widget.track);
    if (!mounted) return;
    final lyrics = result.lyrics;
    setState(() {
      _lyrics = lyrics;
      _lrc = lyrics == null ? null : LrcDocument.tryParse(lyrics.content);
      _message = result.message;
      _loading = false;
      _currentLine = -1;
    });
    _onPositionChanged(force: true);
  }

  void _onPositionChanged({bool force = false}) {
    final lrc = _lrc;
    if (lrc == null || !mounted) return;
    final index = lrc.indexAt(widget.controller.position);
    if (index == _currentLine && !force) return;
    setState(() => _currentLine = index);
    if (index < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final key = _keys[index];
      final context = key?.currentContext;
      if (context != null && context.mounted) {
        Scrollable.ensureVisible(
          context,
          alignment: 0.4,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _edit() async {
    final controller = TextEditingController(text: _lyrics?.content ?? '');
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Editar letra'),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Cole a letra em texto simples ou em formato LRC '
                '(linhas no formato [mm:ss.xx]). A letra manual nunca é '
                'substituída pela busca automática.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                minLines: 8,
                maxLines: 14,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText:
                      '[00:12.00] Primeira linha\n[00:17.50] Segunda linha',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (saved == null) return;
    if (saved.trim().isEmpty) {
      await widget.service.remove(widget.track.id);
      if (mounted) {
        setState(() {
          _lyrics = null;
          _lrc = null;
          _message = 'Letra removida.';
        });
      }
      return;
    }
    final record = await widget.service.saveManual(widget.track.id, saved);
    if (!mounted) return;
    setState(() {
      _lyrics = record;
      _lrc = LrcDocument.tryParse(record.content);
      _message = record.isSynced
          ? 'Letra manual salva (sincronizada).'
          : 'Letra manual salva.';
      _currentLine = -1;
    });
    _onPositionChanged(force: true);
  }

  Future<void> _searchAnother() async {
    setState(() => _loading = true);
    List<LyricCandidate> candidates;
    try {
      candidates = await widget.service.searchCandidates(widget.track);
    } on Exception {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _message = 'Não foi possível buscar letras agora (sem internet?).';
      });
      return;
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (candidates.isEmpty) {
      setState(() => _message = 'Nenhuma versão encontrada no LRCLIB.');
      return;
    }
    final chosen = await showDialog<LyricCandidate>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Buscar outra letra'),
        content: SizedBox(
          width: 520,
          height: 380,
          child: ListView.builder(
            itemCount: candidates.length,
            itemBuilder: (context, index) {
              final candidate = candidates[index];
              final seconds = candidate.durationSeconds;
              return ListTile(
                title: Text(
                  '${candidate.trackName} — ${candidate.artistName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    if (candidate.albumName.isNotEmpty) candidate.albumName,
                    if (seconds != null)
                      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
                    candidate.hasSynced ? 'sincronizada' : 'texto',
                  ].join(' • '),
                ),
                onTap: () => Navigator.pop(context, candidate),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
    if (chosen == null) return;
    final record = await widget.service.saveCandidate(
      widget.track.id,
      chosen,
      replaceManual: true,
    );
    if (!mounted) return;
    setState(() {
      _lyrics = record;
      _lrc = LrcDocument.tryParse(record.content);
      _message = null;
      _currentLine = -1;
    });
    _onPositionChanged(force: true);
  }

  String get _sourceLabel => switch (_lyrics?.source) {
    'manual' => 'Letra manual',
    'tag' => 'Letra do arquivo',
    'lrclib' => 'LRCLIB',
    _ => '',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final track = widget.track;
    final content = _buildContent(theme);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
          child: Row(
            children: [
              TrackCover(path: track.coverPath, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      [
                        track.displayArtist,
                        if (_sourceLabel.isNotEmpty) _sourceLabel,
                        if (_lrc != null) 'sincronizada',
                      ].join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Letra',
                onSelected: (value) {
                  if (value == 'edit') _edit();
                  if (value == 'another') _searchAnother();
                  if (value == 'retry') _load(forceNetwork: true);
                  if (value == 'remove') _edit();
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'edit', child: Text('Editar letra')),
                  PopupMenuItem(value: 'another', child: Text('Buscar outra')),
                  PopupMenuItem(
                    value: 'retry',
                    child: Text('Buscar no LRCLIB'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              _message!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        const SizedBox(height: 4),
        Expanded(
          child: widget.settings.coverBackground
              ? BlurredCoverBackground(
                  coverPath: track.coverPath,
                  child: content,
                )
              : content,
        ),
      ],
    );
  }

  Widget _buildContent(ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final lyrics = _lyrics;
    if (lyrics == null || lyrics.content.trim().isEmpty) {
      return EmptyState(
        icon: Icons.lyrics_outlined,
        title: 'Sem letra para esta música',
        message:
            _message ??
            'Não encontramos letra no arquivo nem no LRCLIB. Você pode colar a '
                'letra manualmente — o app funciona normalmente sem internet.',
        actionLabel: 'Adicionar letra',
        onAction: _edit,
      );
    }

    final lrc = _lrc;
    if (lrc != null) {
      return ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
        itemCount: lrc.lines.length,
        itemBuilder: (context, index) {
          final line = lrc.lines[index];
          final isCurrent = index == _currentLine;
          final key = _keys.putIfAbsent(index, GlobalKey.new);
          return InkWell(
            key: key,
            onTap: () => widget.controller.seek(line.time),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                line.text.isEmpty ? '♪' : line.text,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: isCurrent
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ),
          );
        },
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
      children: [
        SelectableText(
          normalisePlainLyrics(lyrics.content),
          style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
        ),
      ],
    );
  }
}
