import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:just_audio/just_audio.dart';

import '../core/app_settings.dart';
import '../data/database.dart';
import '../data/models.dart';
import '../lyrics/lyrics_service.dart';
import '../playback/playback_controller.dart';
import 'lyrics_view.dart';
import 'queue_sheet.dart';
import 'widgets.dart';

/// Full player. The blurred cover background and the cover-derived accent are
/// only used here (and in the lyrics view), per the product spec.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.controller,
    required this.settings,
    required this.db,
  });

  final PlaybackController controller;
  final AppSettings settings;
  final AuristenDatabase db;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  ColorScheme? _scheme;
  int? _schemeTrackId;
  double? _dragValue;
  StreamSubscription<void>? _subscription;
  late final LyricsService _lyrics = LyricsService(widget.db);

  @override
  void initState() {
    super.initState();
    _subscription = widget.controller.changes.listen((_) {
      if (mounted) {
        _updateAccent();
        setState(() {});
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateAccent();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _updateAccent() async {
    final track = widget.controller.current;
    if (track == null || track.id == _schemeTrackId) return;
    _schemeTrackId = track.id;
    final cover = track.coverPath;
    if (cover == null || !File(cover).existsSync()) {
      if (mounted) setState(() => _scheme = null);
      return;
    }
    final scheme = await ColorScheme.fromImageProvider(
      provider: FileImage(File(cover)),
      brightness: Theme.of(context).brightness,
    );
    if (mounted) setState(() => _scheme = scheme);
  }

  Future<void> _toggleFavorite(MusicTrack track) async {
    await widget.db.setFavorite(track.id, !track.isFavorite);
    if (!mounted) return;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final track = controller.current;
    final theme = Theme.of(context);
    if (track == null) {
      return const Scaffold(body: Center(child: Text('Nada na fila')));
    }
    final duration =
        track.duration ?? controller.player.duration ?? Duration.zero;
    final position = controller.position > duration && duration > Duration.zero
        ? duration
        : controller.position;
    final sliderMax = duration.inMilliseconds.toDouble().clamp(
      1.0,
      double.infinity,
    );
    final sliderValue = (_dragValue ?? position.inMilliseconds.toDouble())
        .clamp(0.0, sliderMax);

    final accent = _scheme;
    final base = theme.copyWith(colorScheme: accent ?? theme.colorScheme);

    final content = Theme(
      data: base,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          leading: IconButton(
            icon: const Icon(Icons.keyboard_arrow_down),
            tooltip: 'Fechar',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text(
            track.displayAlbum == unknownLabel
                ? track.displayArtist
                : track.displayAlbum,
            style: const TextStyle(fontSize: 14),
            overflow: TextOverflow.ellipsis,
          ),
          centerTitle: true,
          actions: [
            IconButton(
              tooltip: 'Letra',
              icon: const Icon(Icons.lyrics_outlined),
              onPressed: () => showLyricsSheet(
                context,
                track: track,
                service: _lyrics,
                controller: controller,
                settings: widget.settings,
              ),
            ),
            IconButton(
              tooltip: 'Fila',
              icon: const Icon(Icons.queue_music),
              onPressed: () => showQueueSheet(context, controller),
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 760;
              final coverSize = wide
                  ? constraints.maxHeight * 0.45
                  : constraints.maxWidth - 96;
              final controls = _PlayerBody(
                controller: controller,
                track: track,
                coverSize: coverSize,
                sliderMax: sliderMax,
                sliderValue: sliderValue,
                onSeekStart: (value) => setState(() => _dragValue = value),
                onSeekChanged: (value) => setState(() => _dragValue = value),
                onSeekEnd: (value) async {
                  setState(() => _dragValue = null);
                  await controller.seek(Duration(milliseconds: value.round()));
                },
                onFavorite: () => _toggleFavorite(track),
                duration: duration,
                position: position,
                wide: wide,
              );
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 32,
                  ),
                  child: Center(child: controls),
                ),
              );
            },
          ),
        ),
      ),
    );

    if (!widget.settings.coverBackground) {
      return Material(color: theme.scaffoldBackgroundColor, child: content);
    }
    return BlurredCoverBackground(coverPath: track.coverPath, child: content);
  }
}

class _PlayerBody extends StatelessWidget {
  const _PlayerBody({
    required this.controller,
    required this.track,
    required this.coverSize,
    required this.sliderMax,
    required this.sliderValue,
    required this.onSeekStart,
    required this.onSeekChanged,
    required this.onSeekEnd,
    required this.onFavorite,
    required this.duration,
    required this.position,
    required this.wide,
  });

  final PlaybackController controller;
  final MusicTrack track;
  final double coverSize;
  final double sliderMax;
  final double sliderValue;
  final ValueChanged<double> onSeekStart;
  final ValueChanged<double> onSeekChanged;
  final ValueChanged<double> onSeekEnd;
  final VoidCallback onFavorite;
  final Duration duration;
  final Duration position;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final cover = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: TrackCover(
            path: track.coverPath,
            size: coverSize.clamp(160.0, 420.0),
            radius: 16,
            cacheWidth: 600,
          ),
        ),
        const SizedBox(height: 28),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: wide
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  Text(
                    track.displayTitle,
                    style: theme.textTheme.headlineSmall,
                    textAlign: wide ? TextAlign.start : TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    track.displayArtist,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: track.isFavorite ? 'Remover dos favoritos' : 'Favoritar',
              iconSize: 28,
              icon: Icon(
                track.isFavorite ? Icons.favorite : Icons.favorite_border,
                color: track.isFavorite ? scheme.primary : null,
              ),
              onPressed: onFavorite,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Slider(
          value: sliderValue,
          max: sliderMax,
          onChanged: onSeekChanged,
          onChangeStart: onSeekStart,
          onChangeEnd: onSeekEnd,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formatPosition(Duration(milliseconds: sliderValue.round())),
                style: theme.textTheme.bodySmall,
              ),
              Text(formatPosition(duration), style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              tooltip: 'Aleatório',
              icon: Icon(
                Icons.shuffle,
                color: controller.shuffle
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
              ),
              onPressed: controller.toggleShuffle,
            ),
            IconButton(
              tooltip: 'Anterior',
              iconSize: 36,
              icon: const Icon(Icons.skip_previous),
              onPressed: controller.previous,
            ),
            IconButton.filled(
              tooltip: controller.playing ? 'Pausar' : 'Tocar',
              iconSize: 40,
              padding: const EdgeInsets.all(14),
              icon: Icon(controller.playing ? Icons.pause : Icons.play_arrow),
              onPressed: controller.togglePlay,
            ),
            IconButton(
              tooltip: 'Próxima',
              iconSize: 36,
              icon: const Icon(Icons.skip_next),
              onPressed: controller.hasNext ? controller.next : null,
            ),
            IconButton(
              tooltip: switch (controller.loopMode) {
                LoopMode.off => 'Repetir: desligado',
                LoopMode.all => 'Repetir: fila',
                LoopMode.one => 'Repetir: música',
              },
              icon: Icon(
                controller.loopMode == LoopMode.one
                    ? Icons.repeat_one
                    : Icons.repeat,
                color: controller.loopMode == LoopMode.off
                    ? scheme.onSurfaceVariant
                    : scheme.primary,
              ),
              onPressed: controller.cycleLoopMode,
            ),
          ],
        ),
        if (controller.error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.errorContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              controller.error!,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Row(
          children: [
            Icon(Icons.volume_down, color: scheme.onSurfaceVariant),
            Expanded(
              child: Slider(
                value: controller.volume,
                onChanged: controller.setVolume,
              ),
            ),
            Icon(Icons.volume_up, color: scheme.onSurfaceVariant),
          ],
        ),
      ],
    );

    if (!wide) return cover;
    return cover;
  }
}
