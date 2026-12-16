import '../data/models.dart';

/// Accumulates the time a track was *actually* heard.
///
/// Rules (from the product spec, section 10):
///  * one session per playback of a track;
///  * paused time never counts;
///  * a jump in the progress bar (seek) is not listened time;
///  * replaying/looping does not double count a jump;
///  * a session is `counted` when at least 50% of the duration was heard.
class ListenTracker {
  ListenTracker({
    required this.durationMs,
    required this.startedAt,
    this.trackId,
    this.title,
    this.artist,
    this.album,
    this.genre,
  });

  final int? trackId;
  final int? durationMs;
  final int startedAt;
  final String? title;
  final String? artist;
  final String? album;
  final String? genre;

  /// Tolerance added to the wall-clock time between two progress events, to
  /// absorb timer jitter. A seek produces a big position jump with almost no
  /// elapsed time, so it does not inflate the listened time.
  static const int tickToleranceMs = 400;

  /// A position advance this much larger than the elapsed wall time is treated
  /// as a seek (for example from the lock screen) and is not counted.
  static const int seekThresholdMs = 1000;

  Duration? _lastPosition;
  DateTime? _lastTickAt;
  int _listenedMs = 0;
  bool _playing = false;

  int get listenedMs => _listenedMs;

  bool get isCounted {
    final duration = durationMs;
    if (duration == null || duration <= 0) return false;
    return _listenedMs >= duration / 2;
  }

  void resume({DateTime? now}) {
    _playing = true;
    _lastPosition = null;
    _lastTickAt = now ?? DateTime.now();
  }

  void pause() {
    _playing = false;
    _lastPosition = null;
    _lastTickAt = null;
  }

  /// Call on every progress tick. [position] is the player position.
  ///
  /// Only the overlap between the position advance and the real elapsed time
  /// is counted, so timer throttling (app in background) still counts playback
  /// while an unannounced jump (for example from the lock screen) does not.
  void onPosition(Duration position, {DateTime? now}) {
    final tick = now ?? DateTime.now();
    final previous = _lastPosition;
    _lastPosition = position;
    final since = _lastTickAt;
    _lastTickAt = tick;
    if (!_playing || previous == null || since == null) return;
    final delta = position.inMilliseconds - previous.inMilliseconds;
    if (delta <= 0) return;
    final elapsed = tick.difference(since).inMilliseconds;
    if (elapsed < 0) return;
    if (delta > elapsed + seekThresholdMs) return;
    final counted = delta < elapsed + tickToleranceMs ? delta : elapsed + tickToleranceMs;
    if (counted <= 0) return;
    _listenedMs += counted;
    final duration = durationMs;
    if (duration != null && duration > 0 && _listenedMs > duration) {
      _listenedMs = duration;
    }
  }

  /// Explicit seek: move the baseline without counting the jump.
  void onSeek(Duration position, {DateTime? now}) {
    _lastPosition = position;
    _lastTickAt = now ?? DateTime.now();
  }

  /// Returns the row to persist, or `null` when nothing was heard.
  ListeningSession? finish({DateTime? now}) {
    if (_listenedMs <= 0) return null;
    final ended = now ?? DateTime.fromMillisecondsSinceEpoch(startedAt);
    return ListeningSession(
      trackId: trackId,
      startedAt: startedAt,
      day: dayKey(ended),
      listenedMs: _listenedMs,
      counted: isCounted,
      durationMs: durationMs,
      title: title,
      artist: artist,
      album: album,
      genre: genre,
    );
  }

  static String dayKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

/// Opens a tracker for [track] with a fresh start timestamp.
ListenTracker trackerFor(MusicTrack track, {DateTime? startedAt}) {
  return ListenTracker(
    trackId: track.id,
    durationMs: track.durationMs,
    startedAt: (startedAt ?? DateTime.now()).millisecondsSinceEpoch,
    title: track.displayTitle,
    artist: track.displayArtist,
    album: track.displayAlbum,
    genre: track.displayGenre,
  );
}
