/// Domain models shared by the data, playback and UI layers.
///
/// This file intentionally has no Flutter imports so it can be unit tested
/// with the plain Dart VM.
library;

const String unknownLabel = 'Desconhecido';

String _clean(String? value) => (value ?? '').trim();

/// A track stored in the local library.
class MusicTrack {
  const MusicTrack({
    required this.id,
    required this.folderId,
    required this.path,
    required this.addedAt,
    this.fileSize,
    this.modifiedAt,
    this.format,
    this.durationMs,
    this.title,
    this.artist,
    this.album,
    this.albumArtist,
    this.genre,
    this.year,
    this.trackNumber,
    this.coverPath,
    this.isFavorite = false,
    this.isMissing = false,
  });

  final int id;
  final int folderId;

  /// File path on Linux, SAF content URI on Android.
  final String path;
  final int? fileSize;
  final int? modifiedAt;
  final String? format;
  final int? durationMs;
  final String? title;
  final String? artist;
  final String? album;
  final String? albumArtist;
  final String? genre;
  final int? year;
  final int? trackNumber;

  /// Local file with the extracted embedded cover, if any.
  final String? coverPath;
  final bool isFavorite;
  final bool isMissing;
  final int addedAt;

  String get displayTitle =>
      _clean(title).isEmpty ? unknownLabel : _clean(title);
  String get displayArtist =>
      _clean(artist).isEmpty ? unknownLabel : _clean(artist);
  String get displayAlbum =>
      _clean(album).isEmpty ? unknownLabel : _clean(album);
  String get displayGenre =>
      _clean(genre).isEmpty ? unknownLabel : _clean(genre);
  String get displayAlbumArtist =>
      _clean(albumArtist).isEmpty ? displayArtist : _clean(albumArtist);

  Duration? get duration => durationMs == null || durationMs! <= 0
      ? null
      : Duration(milliseconds: durationMs!);

  /// URI handed to just_audio. SAF URIs are kept untouched; local paths become
  /// `file://` URIs with proper percent-encoding.
  String get playbackUri =>
      path.startsWith('content://') ? path : Uri.file(path).toString();

  String get extension {
    final explicit = _clean(format).toLowerCase();
    if (explicit.isNotEmpty) return explicit;
    final dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) return '';
    return path.substring(dot + 1).toLowerCase();
  }

  MusicTrack copyWith({
    int? id,
    int? folderId,
    String? path,
    int? fileSize,
    int? modifiedAt,
    String? format,
    int? durationMs,
    String? title,
    String? artist,
    String? album,
    String? albumArtist,
    String? genre,
    int? year,
    int? trackNumber,
    String? coverPath,
    bool? isFavorite,
    bool? isMissing,
    int? addedAt,
  }) {
    return MusicTrack(
      id: id ?? this.id,
      folderId: folderId ?? this.folderId,
      path: path ?? this.path,
      fileSize: fileSize ?? this.fileSize,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      format: format ?? this.format,
      durationMs: durationMs ?? this.durationMs,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      albumArtist: albumArtist ?? this.albumArtist,
      genre: genre ?? this.genre,
      year: year ?? this.year,
      trackNumber: trackNumber ?? this.trackNumber,
      coverPath: coverPath ?? this.coverPath,
      isFavorite: isFavorite ?? this.isFavorite,
      isMissing: isMissing ?? this.isMissing,
      addedAt: addedAt ?? this.addedAt,
    );
  }

  factory MusicTrack.fromRow(Map<String, Object?> row) {
    return MusicTrack(
      id: row['id'] as int,
      folderId: row['folder_id'] as int,
      path: row['path'] as String,
      fileSize: row['file_size'] as int?,
      modifiedAt: row['modified_at'] as int?,
      format: row['format'] as String?,
      durationMs: row['duration_ms'] as int?,
      title: row['title'] as String?,
      artist: row['artist'] as String?,
      album: row['album'] as String?,
      albumArtist: row['album_artist'] as String?,
      genre: row['genre'] as String?,
      year: row['year'] as int?,
      trackNumber: row['track_number'] as int?,
      coverPath: row['cover_path'] as String?,
      isFavorite: (row['is_favorite'] as int? ?? 0) == 1,
      isMissing: (row['is_missing'] as int? ?? 0) == 1,
      addedAt: row['added_at'] as int? ?? 0,
    );
  }
}

/// A folder chosen by the user. On Android this is a persisted SAF tree URI.
class MusicFolder {
  const MusicFolder({
    required this.id,
    required this.path,
    required this.addedAt,
    this.lastScanAt,
  });

  final int id;
  final String path;
  final int addedAt;
  final int? lastScanAt;

  bool get isSaf => path.startsWith('content://');

  /// Folder name shown in the UI.
  ///
  /// Local paths are used verbatim: names like `100% Música` are valid on disk
  /// and must not be percent-decoded (decoding them threw "Illegal percent
  /// encoding in URI" and aborted the whole scan). Only SAF tree URIs are
  /// decoded, and a malformed URI falls back to the raw text.
  String get displayName {
    final trimmed = path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;
    final decoded = isSaf ? _decodeSaf(trimmed) : trimmed;
    final separator = isSaf ? RegExp(r'[/:]') : RegExp(r'/');
    final parts = decoded
        .split(separator)
        .where((part) => part.isNotEmpty)
        .toList();
    return parts.isEmpty ? decoded : parts.last;
  }

  static String _decodeSaf(String text) {
    try {
      return Uri.decodeFull(text);
    } catch (_) {
      return text;
    }
  }

  factory MusicFolder.fromRow(Map<String, Object?> row) => MusicFolder(
    id: row['id'] as int,
    path: row['path'] as String,
    addedAt: row['added_at'] as int,
    lastScanAt: row['last_scan_at'] as int?,
  );
}

class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    required this.createdAt,
    this.coverPath,
    this.trackCount = 0,
  });

  final int id;
  final String name;
  final String? coverPath;
  final int createdAt;
  final int trackCount;

  factory Playlist.fromRow(Map<String, Object?> row) => Playlist(
    id: row['id'] as int,
    name: row['name'] as String,
    coverPath: row['cover_path'] as String?,
    createdAt: row['created_at'] as int,
    trackCount: row['track_count'] as int? ?? 0,
  );
}

/// Artist/album/genre entry shown in the browse views.
class LibraryGroup {
  const LibraryGroup({
    required this.name,
    required this.trackCount,
    required this.durationMs,
    this.subtitle,
    this.coverPath,
  });

  final String name;
  final String? subtitle;
  final String? coverPath;
  final int trackCount;
  final int durationMs;

  String get displayName => _clean(name).isEmpty ? unknownLabel : name;
}

class LyricRecord {
  const LyricRecord({
    required this.trackId,
    required this.content,
    required this.isSynced,
    required this.source,
    required this.updatedAt,
  });

  final int trackId;
  final String content;
  final bool isSynced;

  /// `tag`, `lrclib` or `manual`.
  final String source;
  final int updatedAt;

  bool get isManual => source == 'manual';

  factory LyricRecord.fromRow(Map<String, Object?> row) => LyricRecord(
    trackId: row['track_id'] as int,
    content: row['content'] as String,
    isSynced: (row['is_synced'] as int? ?? 0) == 1,
    source: row['source'] as String,
    updatedAt: row['updated_at'] as int? ?? 0,
  );
}

/// A single listening session, as persisted in `play_history`.
class ListeningSession {
  const ListeningSession({
    required this.startedAt,
    required this.day,
    required this.listenedMs,
    required this.counted,
    required this.durationMs,
    this.trackId,
    this.title,
    this.artist,
    this.album,
    this.genre,
  });

  final int? trackId;
  final int startedAt;
  final String day;
  final int listenedMs;
  final bool counted;
  final int? durationMs;
  final String? title;
  final String? artist;
  final String? album;
  final String? genre;

  Map<String, Object?> toRow() => {
    'track_id': trackId,
    'started_at': startedAt,
    'day': day,
    'listened_ms': listenedMs,
    'counted': counted ? 1 : 0,
    'title': title,
    'artist': artist,
    'album': album,
    'genre': genre,
    'duration_ms': durationMs,
  };
}

/// Month or year selector used by the retrospective.
class StatsPeriod {
  const StatsPeriod({required this.year, this.month});

  final int year;

  /// 1-12 for a month, `null` for a whole year.
  final int? month;

  bool get isYear => month == null;

  DateTime get start => DateTime(year, month ?? 1);

  DateTime get endExclusive =>
      isYear ? DateTime(year + 1) : DateTime(year, month! + 1);

  /// `YYYY-MM` or `YYYY`, used for SQL string comparison on `day`.
  String get startDay => isYear
      ? '$year-01-01'
      : '${year.toString().padLeft(4, '0')}-${month!.toString().padLeft(2, '0')}-01';
  String get endDayExclusive =>
      '${endExclusive.year.toString().padLeft(4, '0')}-'
      '${endExclusive.month.toString().padLeft(2, '0')}-01';

  String get label => isYear ? '$year' : '${monthNames[month! - 1]} de $year';

  String get shortLabel =>
      isYear ? '$year' : '${shortMonthNames[month! - 1]} $year';

  static const monthNames = [
    'Janeiro',
    'Fevereiro',
    'Março',
    'Abril',
    'Maio',
    'Junho',
    'Julho',
    'Agosto',
    'Setembro',
    'Outubro',
    'Novembro',
    'Dezembro',
  ];

  static const shortMonthNames = [
    'Jan',
    'Fev',
    'Mar',
    'Abr',
    'Mai',
    'Jun',
    'Jul',
    'Ago',
    'Set',
    'Out',
    'Nov',
    'Dez',
  ];

  /// Most recent 12 months plus the current year, newest first.
  static List<StatsPeriod> recent({DateTime? now}) {
    final today = now ?? DateTime.now();
    final periods = <StatsPeriod>[];
    for (var year = today.year; year >= today.year - 1; year--) {
      periods.add(StatsPeriod(year: year));
    }
    for (var i = 0; i < 12; i++) {
      final date = DateTime(today.year, today.month - i);
      periods.add(StatsPeriod(year: date.year, month: date.month));
    }
    return periods;
  }

  String get key =>
      isYear ? '$year' : '$year-${month!.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) =>
      other is StatsPeriod && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => key;
}

class RankedItem {
  const RankedItem({
    required this.label,
    required this.value,
    this.subtitle,
    this.coverPath,
  });

  final String label;
  final String? subtitle;
  final int value;
  final String? coverPath;
}

class DayTotal {
  const DayTotal({required this.day, required this.listenedMs});
  final String day;
  final int listenedMs;
}

/// Everything the retrospective screen shows for one period.
class Retrospective {
  const Retrospective({
    required this.period,
    required this.totalListenedMs,
    required this.playCount,
    required this.topTracks,
    required this.topArtists,
    required this.bestDay,
    required this.longestStreakDays,
    this.bestMonth,
  });

  final StatsPeriod period;
  final int totalListenedMs;
  final int playCount;
  final List<RankedItem> topTracks;
  final List<RankedItem> topArtists;
  final DayTotal? bestDay;
  final int longestStreakDays;

  /// Only filled for a yearly period: name + listened time.
  final RankedItem? bestMonth;

  bool get hasData => totalListenedMs > 0;
}

class ScannedTrack {
  const ScannedTrack({
    required this.folderId,
    required this.path,
    required this.fileSize,
    required this.modifiedAt,
    required this.format,
    required this.addedAt,
    this.durationMs,
    this.title,
    this.artist,
    this.album,
    this.albumArtist,
    this.genre,
    this.year,
    this.trackNumber,
    this.coverBytes,
    this.coverMimeType,
    this.embeddedLyrics,
  });

  final int folderId;
  final String path;
  final int? fileSize;
  final int? modifiedAt;
  final String? format;
  final int addedAt;
  final int? durationMs;
  final String? title;
  final String? artist;
  final String? album;
  final String? albumArtist;
  final String? genre;
  final int? year;
  final int? trackNumber;
  final List<int>? coverBytes;
  final String? coverMimeType;
  final String? embeddedLyrics;
}

class ScanProgress {
  const ScanProgress({
    this.running = false,
    this.done = false,
    this.folderName,
    this.filesFound = 0,
    this.processed = 0,
    this.added = 0,
    this.updated = 0,
    this.skipped = 0,
    this.errors = 0,
    this.currentFile,
    this.message,
  });

  final bool running;
  final bool done;
  final String? folderName;
  final int filesFound;
  final int processed;
  final int added;
  final int updated;
  final int skipped;
  final int errors;
  final String? currentFile;
  final String? message;

  double get fraction =>
      filesFound == 0 ? 0 : (processed / filesFound).clamp(0.0, 1.0);

  static const Object _keep = Object();

  ScanProgress copyWith({
    bool? running,
    bool? done,
    String? folderName,
    int? filesFound,
    int? processed,
    int? added,
    int? updated,
    int? skipped,
    int? errors,
    Object? currentFile = _keep,
    Object? message = _keep,
  }) {
    return ScanProgress(
      running: running ?? this.running,
      done: done ?? this.done,
      folderName: folderName ?? this.folderName,
      filesFound: filesFound ?? this.filesFound,
      processed: processed ?? this.processed,
      added: added ?? this.added,
      updated: updated ?? this.updated,
      skipped: skipped ?? this.skipped,
      errors: errors ?? this.errors,
      currentFile: currentFile == _keep
          ? this.currentFile
          : currentFile as String?,
      message: message == _keep ? this.message : message as String?,
    );
  }

  /// Short text describing the scan, used by the library header.
  String get label {
    if (done) return message ?? 'Varredura concluída.';
    if (currentFile != null) {
      return '$processed de $filesFound • $currentFile';
    }
    if (filesFound > 0 && processed == 0) {
      return 'Lendo $filesFound arquivos...';
    }
    return message ?? 'Procurando arquivos...';
  }
}
