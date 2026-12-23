import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart' as service;
import 'package:just_audio/just_audio.dart';

import '../data/database.dart';
import '../data/models.dart';
import '../stats/listen_tracker.dart';

/// Plays the library queue, remembers listening sessions and publishes the
/// state to the Android media notification through [service.AudioHandler].
class PlaybackController {
  PlaybackController(this.db, {AudioPlayer? player})
      : player = player ?? AudioPlayer();

  final AuristenDatabase db;
  final AudioPlayer player;

  final List<MusicTrack> _queue = [];
  // Ordem original da fila, guardada enquanto o aleatório está ligado.
  List<MusicTrack> _originalQueue = [];
  // Músicas já tocadas, da mais antiga para a mais recente, para o botão voltar.
  final List<MusicTrack> _history = [];
  static const int _maxHistory = 200;
  int? _pendingBackIndex;
  bool _reloading = false;
  int _index = -1;
  Duration _position = Duration.zero;
  bool _playing = false;
  bool _completed = false;
  double _volume = 1.0;
  bool _shuffle = false;
  LoopMode _loopMode = LoopMode.off;
  String? _error;
  ListenTracker? _tracker;
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  /// Set on Android after `AudioService.init`.
  AuristenAudioHandler? handler;

  final StreamController<void> _changes = StreamController<void>.broadcast();
  final StreamController<void> _favoriteChanges =
      StreamController<void>.broadcast();

  /// Dispara depois que uma música é favoritada ou desfavoritada, para as
  /// listas (aba Favoritas, estrelas) recarregarem.
  Stream<void> get favoriteChanges => _favoriteChanges.stream;

  List<MusicTrack> get queue => List.unmodifiable(_queue);
  int get index => _index;
  MusicTrack? get current =>
      _index >= 0 && _index < _queue.length ? _queue[_index] : null;
  Duration get position => _position;
  bool get playing => _playing;
  bool get shuffle => _shuffle;
  LoopMode get loopMode => _loopMode;
  double get volume => _volume;
  String? get error => _error;
  bool get hasNext => _index >= 0 && _index + 1 < _queue.length;
  bool get hasPrevious => _index > 0;

  Future<void> init() async {
    _subscriptions.add(player.positionStream.listen((position) {
      _position = position;
      _tracker?.onPosition(position);
      _changes.add(null);
      handler?.publish();
    }));
    _subscriptions.add(player.playerStateStream.listen((state) {
      final wasPlaying = _playing;
      _playing = state.playing && state.processingState != ProcessingState.completed;
      _completed = state.processingState == ProcessingState.completed;
      if (_playing && !wasPlaying) {
        _tracker?.resume();
      } else if (!_playing && wasPlaying) {
        _tracker?.pause();
      }
      if (_completed) {
        _tracker?.pause();
        _finishSession();
      }
      _changes.add(null);
      handler?.publish();
    }));
    _subscriptions.add(player.currentIndexStream.listen((index) {
      if (index == null || index == _index) return;
      final leaving = current;
      final goingBack = _pendingBackIndex == index;
      _pendingBackIndex = null;
      if (leaving != null && !goingBack && !_reloading) _pushHistory(leaving);
      _finishSession();
      _index = index;
      _position = Duration.zero;
      _startSession();
      _changes.add(null);
      handler?.publish();
    }));
    _subscriptions.add(player.errorStream.listen((error) {
      _error = _describeError(error);
      _changes.add(null);
    }));
  }

  Stream<void> get changes => _changes.stream;

  Future<void> setQueue(
    List<MusicTrack> tracks, {
    int startIndex = 0,
    bool autoPlay = true,
  }) async {
    if (tracks.isEmpty) return;
    final replaced = current;
    if (replaced != null) _pushHistory(replaced);
    _finishSession();
    _queue
      ..clear()
      ..addAll(tracks);
    _originalQueue = List.of(tracks);
    final index = startIndex.clamp(0, tracks.length - 1);
    _index = index;
    _error = null;
    try {
      await player.setAudioSources(
        [for (final track in tracks) AudioSource.uri(Uri.parse(track.playbackUri))],
        initialIndex: index,
        initialPosition: Duration.zero,
      );
      _position = Duration.zero;
      _startSession();
      if (autoPlay) {
        await player.play();
      }
      _changes.add(null);
      handler?.publish();
    } catch (error) {
      _error = _describeError(error);
      _changes.add(null);
    }
  }

  /// Começa a tocar [tracks] em ordem aleatória, sem precisar escolher a
  /// primeira música. O modo aleatório fica ligado (o botão do player aparece
  /// ativo) e, ao desligá-lo, a fila volta à ordem original.
  Future<void> playShuffled(List<MusicTrack> tracks) async {
    if (tracks.isEmpty) return;
    final shuffled = [...tracks]..shuffle();
    _shuffle = true;
    await setQueue(shuffled);
    _originalQueue = List.of(tracks);
    _changes.add(null);
    handler?.publish();
  }

  Future<void> addToQueue(List<MusicTrack> tracks, {bool next = false}) async {
    if (tracks.isEmpty) return;
    final position = _position;
    final playingNow = _playing;
    if (next && _index >= 0) {
      _queue.insertAll(_index + 1, tracks);
    } else {
      _queue.addAll(tracks);
    }
    if (_queue.length == tracks.length) {
      await setQueue(tracks, autoPlay: playingNow);
      return;
    }
    await _reloadQueue(position: position, keepPosition: true, play: playingNow);
  }

  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;
    final removingCurrent = index == _index;
    _queue.removeAt(index);
    if (_queue.isEmpty) {
      await clearQueue();
      return;
    }
    if (removingCurrent) {
      _finishSession();
      _index = index.clamp(0, _queue.length - 1);
      await _reloadQueue(position: Duration.zero, play: _playing);
      _startSession();
    } else {
      if (index < _index) _index -= 1;
      final position = _position;
      await _reloadQueue(position: position, keepPosition: true, play: _playing);
    }
  }

  Future<void> moveQueueItem(int from, int to) async {
    if (from < 0 || from >= _queue.length || to < 0 || to >= _queue.length) return;
    final track = _queue.removeAt(from);
    _queue.insert(to, track);
    if (_index == from) {
      _index = to;
    } else if (from < _index && to >= _index) {
      _index -= 1;
    } else if (from > _index && to <= _index) {
      _index += 1;
    }
    await _reloadQueue(position: _position, keepPosition: true, play: _playing);
  }

  Future<void> clearQueue() async {
    _finishSession();
    _queue.clear();
    _originalQueue = [];
    _history.clear();
    _index = -1;
    _position = Duration.zero;
    _playing = false;
    await player.stop();
    _changes.add(null);
    handler?.publish();
  }

  Future<void> _reloadQueue({
    Duration position = Duration.zero,
    bool keepPosition = false,
    bool play = false,
  }) async {
    if (_queue.isEmpty) return clearQueue();
    final index = _index.clamp(0, _queue.length - 1);
    _index = index;
    _reloading = true;
    try {
      await player.setAudioSources(
        [for (final track in _queue) AudioSource.uri(Uri.parse(track.playbackUri))],
        initialIndex: index,
        initialPosition: keepPosition ? position : Duration.zero,
      );
      if (play) await player.play();
    } catch (error) {
      _error = _describeError(error);
    } finally {
      _reloading = false;
    }
    _changes.add(null);
    handler?.publish();
  }

  Future<void> play() async {
    if (_queue.isEmpty) return;
    if (_tracker == null) _startSession();
    _tracker?.resume();
    await player.play();
  }

  Future<void> pause() async {
    _tracker?.pause();
    await player.pause();
  }

  Future<void> togglePlay() async => _playing ? pause() : play();

  Future<void> next() async {
    if (!hasNext) return;
    await player.seekToNext();
  }

  void _pushHistory(MusicTrack track) {
    if (_history.isNotEmpty && _history.last.id == track.id) return;
    _history.add(track);
    if (_history.length > _maxHistory) _history.removeAt(0);
  }

  /// Volta para a música tocada antes (histórico). Sem histórico, cai no
  /// comportamento antigo: faixa anterior da fila ou início da música.
  Future<void> previous() async {
    if (_position.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }
    while (_history.isNotEmpty) {
      final track = _history.removeLast();
      final at = _queue.indexWhere((t) => t.id == track.id);
      if (at < 0) continue;
      if (at == _index) {
        await seek(Duration.zero);
        return;
      }
      _pendingBackIndex = at;
      await player.seek(Duration.zero, index: at);
      return;
    }
    if (hasPrevious) {
      await player.seekToPrevious();
    } else {
      await seek(Duration.zero);
    }
  }

  Future<void> seek(Duration position) async {
    _position = position;
    _tracker?.onSeek(position);
    await player.seek(position);
    _changes.add(null);
    handler?.publish();
  }

  Future<void> seekBy(Duration delta) => seek(_position + delta);

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
    await player.setVolume(_volume);
    _changes.add(null);
  }

  /// Embaralha a própria fila do app em vez de usar o shuffle do backend de
  /// áudio: no Linux o backend (mpv) reordena a playlist por dentro e o índice
  /// que ele informa deixa de bater com [_queue].
  Future<void> toggleShuffle() async {
    _shuffle = !_shuffle;
    final now = current;
    if (now == null) {
      _changes.add(null);
      handler?.publish();
      return;
    }
    if (_shuffle) {
      _originalQueue = List.of(_queue);
      final rest = [..._queue]..removeAt(_index);
      rest.shuffle();
      _queue
        ..clear()
        ..add(now)
        ..addAll(rest);
      _index = 0;
    } else {
      final inQueue = {for (final t in _queue) t.id};
      final known = {for (final t in _originalQueue) t.id};
      final restored = [
        ..._originalQueue.where((t) => inQueue.contains(t.id)),
        ..._queue.where((t) => !known.contains(t.id)),
      ];
      final at = restored.indexWhere((t) => t.id == now.id);
      _queue
        ..clear()
        ..addAll(restored);
      _index = at < 0 ? 0 : at;
      _originalQueue = [];
    }
    await _reloadQueue(position: _position, keepPosition: true, play: _playing);
    _changes.add(null);
    handler?.publish();
  }

  Future<void> cycleLoopMode() async {
    _loopMode = switch (_loopMode) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    };
    await player.setLoopMode(_loopMode);
    _changes.add(null);
    handler?.publish();
  }

  void _startSession() {
    final track = current;
    if (track == null) return;
    _tracker = trackerFor(track);
    if (_playing) _tracker!.resume();
  }

  void _finishSession() {
    final tracker = _tracker;
    _tracker = null;
    final session = tracker?.finish();
    if (session != null) {
      unawaited(db.insertHistory(session));
    }
  }

  /// Persists the current session (pause, app close, tests).
  Future<void> flushSession() async {
    final tracker = _tracker;
    _tracker = null;
    final session = tracker?.finish();
    if (session != null) await db.insertHistory(session);
    _startSession();
  }

  String _describeError(Object error) {
    final text = error.toString();
    if (error is PlayerException) {
      return 'Não foi possível tocar este arquivo (código ${error.code}). '
          'O arquivo não foi alterado.';
    }
    if (error is UnsupportedError) {
      return 'Formato não suportado por este dispositivo.';
    }
    if (text.contains('content://') || error is FileSystemException) {
      return 'Arquivo indisponível. Verifique se ele ainda está na pasta.';
    }
    return 'Erro ao tocar o arquivo. O arquivo não foi alterado.';
  }

  /// Salva o favorito no banco e atualiza as cópias da música que ficam na
  /// fila e no histórico de reprodução. Sem isso, o coração do player continua
  /// mostrando o valor antigo (a fila guarda uma cópia da música).
  Future<void> setFavorite(int trackId, bool value) async {
    await db.setFavorite(trackId, value);
    void update(List<MusicTrack> list) {
      for (var i = 0; i < list.length; i++) {
        if (list[i].id == trackId && list[i].isFavorite != value) {
          list[i] = list[i].copyWith(isFavorite: value);
        }
      }
    }

    update(_queue);
    update(_originalQueue);
    update(_history);
    _changes.add(null);
    _favoriteChanges.add(null);
  }

  Future<void> dispose() async {
    await flushSession();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _changes.close();
    await _favoriteChanges.close();
    await player.dispose();
  }
}

/// Android media notification / lock screen bridge.
///
/// On Linux this class is never instantiated; playback works in-app only.
class AuristenAudioHandler extends service.BaseAudioHandler {
  AuristenAudioHandler(this.controller);

  final PlaybackController controller;

  void publish() {
    final track = controller.current;
    final playing = controller.playing;
    final queue = controller.queue;
    if (track == null) {
      mediaItem.add(null);
      playbackState.add(playbackState.value.copyWith(playing: false));
      return;
    }
    mediaItem.add(service.MediaItem(
      id: track.id.toString(),
      title: track.displayTitle,
      artist: track.displayArtist,
      album: track.displayAlbum,
      duration: track.duration,
      artUri: track.coverPath == null ? null : Uri.file(track.coverPath!),
    ));
    this.queue.add([
      for (final item in queue)
        service.MediaItem(
          id: item.id.toString(),
          title: item.displayTitle,
          artist: item.displayArtist,
          album: item.displayAlbum,
          duration: item.duration,
          artUri: item.coverPath == null ? null : Uri.file(item.coverPath!),
        ),
    ]);
    playbackState.add(playbackState.value.copyWith(
      controls: [
        service.MediaControl.skipToPrevious,
        if (playing) service.MediaControl.pause else service.MediaControl.play,
        service.MediaControl.skipToNext,
      ],
      systemActions: const {
        service.MediaAction.seek,
        service.MediaAction.setRepeatMode,
        service.MediaAction.setShuffleMode,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: service.AudioProcessingState.ready,
      playing: playing,
      updatePosition: controller.position,
      bufferedPosition: controller.player.bufferedPosition,
      speed: 1.0,
      queueIndex: controller.index,
      repeatMode: switch (controller.loopMode) {
        LoopMode.off => service.AudioServiceRepeatMode.none,
        LoopMode.all => service.AudioServiceRepeatMode.all,
        LoopMode.one => service.AudioServiceRepeatMode.one,
      },
      shuffleMode: controller.shuffle
          ? service.AudioServiceShuffleMode.all
          : service.AudioServiceShuffleMode.none,
    ));
  }

  @override
  Future<void> play() => controller.play();

  @override
  Future<void> pause() => controller.pause();

  @override
  Future<void> seek(Duration position) => controller.seek(position);

  @override
  Future<void> skipToNext() => controller.next();

  @override
  Future<void> skipToPrevious() => controller.previous();

  @override
  Future<void> stop() async {
    await controller.pause();
    await super.stop();
  }

  @override
  Future<void> setRepeatMode(service.AudioServiceRepeatMode repeatMode) async {
    while (controller.loopMode.name != repeatMode.name) {
      await controller.cycleLoopMode();
    }
  }

  @override
  Future<void> setShuffleMode(service.AudioServiceShuffleMode shuffleMode) async {
    final wantShuffle = shuffleMode != service.AudioServiceShuffleMode.none;
    if (wantShuffle != controller.shuffle) await controller.toggleShuffle();
  }
}
