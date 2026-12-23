import '../data/database.dart';
import '../data/models.dart';
import 'lrclib_client.dart';
import 'lrc.dart';

enum LyricsStatus { cached, downloaded, notFound, offline, error }

class LyricsResult {
  const LyricsResult({required this.status, this.lyrics, this.message});

  final LyricsStatus status;
  final LyricRecord? lyrics;
  final String? message;

  bool get hasLyrics => lyrics != null;
}

/// Resolves lyrics for a track:
///   1. anything already stored (tag, LRCLIB cache or manual edit);
///   2. LRCLIB search (title + artist + album + duration).
///
/// Manual lyrics are never replaced by an automatic search — that rule is
/// enforced both here and inside [AuristenDatabase.saveLyrics].
class LyricsService {
  LyricsService(this.db, {LrclibClient? client}) : client = client ?? LrclibClient();

  final AuristenDatabase db;
  final LrclibClient client;

  Future<LyricsResult> resolve(MusicTrack track) async {
    final cached = await db.lyrics(track.id);
    if (cached != null && cached.content.trim().isNotEmpty) {
      return LyricsResult(status: LyricsStatus.cached, lyrics: cached);
    }
    return fetchFromNetwork(track);
  }

  Future<LyricsResult> fetchFromNetwork(MusicTrack track) async {
    try {
      final candidates = await searchCandidates(track);
      if (candidates.isEmpty) {
        return const LyricsResult(
          status: LyricsStatus.notFound,
          message: 'Nenhuma letra encontrada no LRCLIB.',
        );
      }
      final best = LrclibClient.pickBest(
        candidates,
        title: track.displayTitle,
        artist: track.displayArtist,
        album: track.album,
        durationMs: track.durationMs,
      );
      if (best == null) {
        return const LyricsResult(
          status: LyricsStatus.notFound,
          message: 'As letras encontradas não parecem ser desta música.',
        );
      }
      return LyricsResult(
        status: LyricsStatus.downloaded,
        lyrics: await saveCandidate(track.id, best),
      );
    } on Exception catch (error) {
      return LyricsResult(
        status: LyricsStatus.offline,
        message: 'Não foi possível buscar letras agora (sem internet?). '
            'O app continua funcionando normalmente. $error'.trim(),
      );
    }
  }

  Future<List<LyricCandidate>> searchCandidates(MusicTrack track) {
    return client.search(
      title: track.displayTitle,
      artist: track.displayArtist,
      album: track.album,
      durationMs: track.durationMs,
    );
  }

  /// Stores a candidate picked by the user ("Buscar outra"). An explicit
  /// choice replaces even a manual lyric.
  Future<LyricRecord> saveCandidate(int trackId, LyricCandidate candidate,
      {bool replaceManual = false}) async {
    final content = candidate.bestContent;
    final synced = LrcDocument.tryParse(content) != null;
    if (replaceManual) await db.deleteLyrics(trackId);
    await db.saveLyrics(
      trackId: trackId,
      content: content,
      isSynced: synced,
      source: 'lrclib',
    );
    return (await db.lyrics(trackId))!;
  }

  Future<LyricRecord> saveManual(int trackId, String content) async {
    final trimmed = content.trim();
    final synced = LrcDocument.tryParse(trimmed) != null;
    await db.saveLyrics(
      trackId: trackId,
      content: trimmed,
      isSynced: synced,
      source: 'manual',
    );
    return (await db.lyrics(trackId))!;
  }

  Future<void> remove(int trackId) => db.deleteLyrics(trackId);
}
