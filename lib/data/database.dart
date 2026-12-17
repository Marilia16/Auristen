import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../stats/history_sync.dart';
import 'alphabetical.dart';
import 'models.dart';
import 'schema.dart';

/// Opens (and creates) the local SQLite database.
///
/// Linux uses the FFI implementation; Android uses the platform one.
class AuristenDatabase {
  AuristenDatabase._(this.db);

  /// Test helper: wraps an already opened database.
  AuristenDatabase.forTesting(this.db);

  final Database db;

  static Future<AuristenDatabase> open({String? overridePath}) async {
    if (!Platform.isAndroid) {
      sqfliteFfiInit();
    }
    final factory = Platform.isAndroid ? databaseFactory : databaseFactoryFfi;
    final dir = await getApplicationSupportDirectory();
    final dbPath = overridePath ?? p.join(dir.path, 'auristen.db');
    final database = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) async {
          for (final statement in schemaStatements) {
            await db.execute(statement);
          }
        },
      ),
    );
    return AuristenDatabase._(database);
  }

  Future<void> close() => db.close();

  // ---------------------------------------------------------------- folders

  Future<List<MusicFolder>> folders() async {
    final rows = await db.query('folders', orderBy: 'added_at ASC');
    return rows.map(MusicFolder.fromRow).toList();
  }

  Future<int> addFolder(String path) async {
    final existing = await db.query(
      'folders',
      where: 'path = ?',
      whereArgs: [path],
      limit: 1,
    );
    if (existing.isNotEmpty) return existing.first['id'] as int;
    return db.insert('folders', {
      'path': path,
      'added_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// Removes the folder association only. Never touches audio files.
  Future<void> removeFolder(int id) =>
      db.delete('folders', where: 'id = ?', whereArgs: [id]);

  Future<void> markFolderScanned(int id) => db.update(
    'folders',
    {'last_scan_at': DateTime.now().millisecondsSinceEpoch},
    where: 'id = ?',
    whereArgs: [id],
  );

  // ----------------------------------------------------------------- tracks

  Future<List<MusicTrack>> tracks({
    bool favoritesOnly = false,
    bool includeMissing = false,
  }) async {
    final conditions = <String>[];
    if (favoritesOnly) conditions.add('is_favorite = 1');
    if (!includeMissing) conditions.add('is_missing = 0');
    final rows = await db.query(
      'tracks',
      where: conditions.isEmpty ? null : conditions.join(' AND '),
      orderBy: 'title COLLATE NOCASE',
    );
    // SQLite cannot fold accents, so the final order is applied here:
    // "Água" next to "Agua", "abençoada" before "Banda".
    final tracks = rows.map(MusicTrack.fromRow).toList();
    tracks.sort(
      (a, b) => compareAlphabetically(a.displayTitle, b.displayTitle),
    );
    return tracks;
  }

  Future<MusicTrack?> track(int id) async {
    final rows = await db.query(
      'tracks',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : MusicTrack.fromRow(rows.first);
  }

  Future<List<MusicTrack>> tracksOfAlbum(
    String album,
    String albumArtist,
  ) async {
    final rows = await db.query(
      'tracks',
      where: 'album = ? AND COALESCE(album_artist, artist, \'\') = ? AND is_missing = 0',
      whereArgs: [album, albumArtist],
      orderBy: 'track_number, title COLLATE NOCASE',
    );
    return rows.map(MusicTrack.fromRow).toList();
  }

  Future<void> setFavorite(int id, bool favorite) => db.update(
    'tracks',
    {'is_favorite': favorite ? 1 : 0},
    where: 'id = ?',
    whereArgs: [id],
  );

  /// `path -> modified_at` for every indexed track of the folder.
  Future<Map<String, int?>> indexedFiles(int folderId) async {
    final rows = await db.query(
      'tracks',
      columns: ['path', 'modified_at'],
      where: 'folder_id = ?',
      whereArgs: [folderId],
    );
    return {
      for (final row in rows) row['path'] as String: row['modified_at'] as int?,
    };
  }

  Future<void> setMissing(
    Iterable<String> paths, {
    required bool missing,
  }) async {
    if (paths.isEmpty) return;
    final batch = db.batch();
    for (final path in paths) {
      batch.update(
        'tracks',
        {'is_missing': missing ? 1 : 0},
        where: 'path = ?',
        whereArgs: [path],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<int> upsertScannedTrack(
    ScannedTrack track, {
    String? coverPath,
  }) async {
    final values = {
      'folder_id': track.folderId,
      'path': track.path,
      'file_size': track.fileSize,
      'modified_at': track.modifiedAt,
      'format': track.format,
      'duration_ms': track.durationMs,
      'title': track.title,
      'artist': track.artist,
      'album': track.album,
      'album_artist': track.albumArtist,
      'genre': track.genre,
      'year': track.year,
      'track_number': track.trackNumber,
      'cover_path': coverPath,
      'is_missing': 0,
    };
    final existing = await db.query(
      'tracks',
      columns: ['id'],
      where: 'path = ?',
      whereArgs: [track.path],
      limit: 1,
    );
    if (existing.isEmpty) {
      values['added_at'] = track.addedAt;
      return db.insert('tracks', values);
    }
    final id = existing.first['id'] as int;
    await db.update('tracks', values, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  Future<void> updateCoverPath(int id, String? coverPath) => db.update(
    'tracks',
    {'cover_path': coverPath},
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<List<LibraryGroup>> artists() async {
    final rows = await db.rawQuery('''
      SELECT COALESCE(artist, '') AS name, COUNT(*) AS track_count,
             SUM(COALESCE(duration_ms, 0)) AS duration_ms,
             (SELECT cover_path FROM tracks t2 WHERE COALESCE(t2.artist, '') = COALESCE(t.artist, '')
                AND t2.cover_path IS NOT NULL AND t2.is_missing = 0 LIMIT 1) AS cover_path
      FROM tracks t WHERE is_missing = 0
      GROUP BY COALESCE(artist, '') ORDER BY name COLLATE NOCASE
    ''');
    return rows
        .map(
          (row) => LibraryGroup(
            name: row['name'] as String? ?? '',
            trackCount: row['track_count'] as int? ?? 0,
            durationMs: (row['duration_ms'] as num?)?.toInt() ?? 0,
            coverPath: row['cover_path'] as String?,
          ),
        )
        .toList();
  }

  Future<List<LibraryGroup>> albums() async {
    final rows = await db.rawQuery('''
      SELECT COALESCE(album, '') AS name, COALESCE(album_artist, artist, '') AS subtitle,
             COUNT(*) AS track_count, SUM(COALESCE(duration_ms, 0)) AS duration_ms,
             (SELECT cover_path FROM tracks t2 WHERE COALESCE(t2.album, '') = COALESCE(t.album, '')
                AND t2.cover_path IS NOT NULL AND t2.is_missing = 0 LIMIT 1) AS cover_path
      FROM tracks t WHERE is_missing = 0
      GROUP BY COALESCE(album, ''), COALESCE(album_artist, artist, '')
      ORDER BY name COLLATE NOCASE
    ''');
    return rows
        .map(
          (row) => LibraryGroup(
            name: row['name'] as String? ?? '',
            subtitle: row['subtitle'] as String? ?? '',
            trackCount: row['track_count'] as int? ?? 0,
            durationMs: (row['duration_ms'] as num?)?.toInt() ?? 0,
            coverPath: row['cover_path'] as String?,
          ),
        )
        .toList();
  }

  Future<List<LibraryGroup>> genres() async {
    final rows = await db.rawQuery('''
      SELECT COALESCE(genre, '') AS name, COUNT(*) AS track_count,
             SUM(COALESCE(duration_ms, 0)) AS duration_ms
      FROM tracks WHERE is_missing = 0
      GROUP BY COALESCE(genre, '') ORDER BY name COLLATE NOCASE
    ''');
    return rows
        .map(
          (row) => LibraryGroup(
            name: row['name'] as String? ?? '',
            trackCount: row['track_count'] as int? ?? 0,
            durationMs: (row['duration_ms'] as num?)?.toInt() ?? 0,
          ),
        )
        .toList();
  }

  Future<List<MusicTrack>> byArtist(String artist) async {
    final rows = await db.query(
      'tracks',
      where: 'COALESCE(artist, \'\') = ? AND is_missing = 0',
      whereArgs: [artist],
      orderBy: 'title COLLATE NOCASE',
    );
    final tracks = rows.map(MusicTrack.fromRow).toList();
    tracks.sort(
      (a, b) => compareAlphabetically(a.displayTitle, b.displayTitle),
    );
    return tracks;
  }

  Future<List<MusicTrack>> byGenre(String genre) async {
    final rows = await db.query(
      'tracks',
      where: 'COALESCE(genre, \'\') = ? AND is_missing = 0',
      whereArgs: [genre],
      orderBy: 'artist COLLATE NOCASE, album COLLATE NOCASE, track_number',
    );
    return rows.map(MusicTrack.fromRow).toList();
  }

  // -------------------------------------------------------------- playlists

  Future<List<Playlist>> playlists() async {
    final rows = await db.rawQuery('''
      SELECT p.*, (SELECT COUNT(*) FROM playlist_tracks pt WHERE pt.playlist_id = p.id) AS track_count
      FROM playlists p ORDER BY p.created_at DESC
    ''');
    return rows.map(Playlist.fromRow).toList();
  }

  Future<int> createPlaylist(String name) async => db.insert('playlists', {
    'name': name,
    'created_at': DateTime.now().millisecondsSinceEpoch,
  });

  Future<void> renamePlaylist(int id, String name) =>
      db.update('playlists', {'name': name}, where: 'id = ?', whereArgs: [id]);

  Future<void> setPlaylistCover(int id, String? coverPath) => db.update(
    'playlists',
    {'cover_path': coverPath},
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<void> deletePlaylist(int id) =>
      db.delete('playlists', where: 'id = ?', whereArgs: [id]);

  Future<List<MusicTrack>> playlistTracks(int playlistId) async {
    final rows = await db.rawQuery(
      '''
      SELECT t.* FROM playlist_tracks pt JOIN tracks t ON t.id = pt.track_id
      WHERE pt.playlist_id = ? ORDER BY pt.position ASC, pt.id ASC
    ''',
      [playlistId],
    );
    return rows.map(MusicTrack.fromRow).toList();
  }

  Future<void> addToPlaylist(int playlistId, Iterable<int> trackIds) async {
    final maxRow = await db.rawQuery(
      'SELECT COALESCE(MAX(position), -1) AS max_pos FROM playlist_tracks WHERE playlist_id = ?',
      [playlistId],
    );
    var position = (maxRow.first['max_pos'] as int? ?? -1) + 1;
    final batch = db.batch();
    for (final id in trackIds) {
      batch.insert('playlist_tracks', {
        'playlist_id': playlistId,
        'track_id': id,
        'position': position++,
      });
    }
    await batch.commit(noResult: true);
  }

  Future<void> removeFromPlaylist(int playlistId, int trackId) => db.delete(
    'playlist_tracks',
    where: 'playlist_id = ? AND track_id = ?',
    whereArgs: [playlistId, trackId],
  );

  Future<void> reorderPlaylist(
    int playlistId,
    List<int> orderedTrackIds,
  ) async {
    final batch = db.batch();
    for (var i = 0; i < orderedTrackIds.length; i++) {
      batch.update(
        'playlist_tracks',
        {'position': i},
        where: 'playlist_id = ? AND track_id = ?',
        whereArgs: [playlistId, orderedTrackIds[i]],
      );
    }
    await batch.commit(noResult: true);
  }

  // ---------------------------------------------------------------- history

  Future<void> insertHistory(ListeningSession session) =>
      db.insert('play_history', session.toRow());

  /// Whole listening history, oldest first, for the export file.
  Future<List<Map<String, Object?>>> historyRows() => db.query(
    'play_history',
    columns: historyColumns,
    orderBy: 'started_at ASC, id ASC',
  );

  /// Adds history rows that came from another device. Rows that already exist
  /// (see [historyKey]) are skipped, so importing the same file twice changes
  /// nothing. Everything is saved in one transaction: either all new rows
  /// enter or none does.
  Future<HistoryImportResult> importHistory(
    List<Map<String, Object?>> rows,
  ) async {
    final existing = await db.query(
      'play_history',
      columns: ['started_at', 'title', 'artist', 'listened_ms'],
    );
    final seen = {for (final row in existing) historyKey(row)};
    var added = 0;
    var duplicates = 0;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final row in rows) {
        if (!seen.add(historyKey(row))) {
          duplicates++;
          continue;
        }
        batch.insert('play_history', {
          for (final column in historyColumns) column: row[column],
        });
        added++;
      }
      await batch.commit(noResult: true);
    });
    return HistoryImportResult(added: added, duplicates: duplicates);
  }

  Future<Retrospective> retrospective(StatsPeriod period) async {
    final start = period.startDay;
    final end = period.endDayExclusive;
    final args = [start, end];
    const range = 'day >= ? AND day < ?';

    final totals = await db.rawQuery(
      'SELECT COALESCE(SUM(listened_ms), 0) AS ms, '
      'COALESCE(SUM(counted), 0) AS plays FROM play_history WHERE $range',
      args,
    );
    final totalMs = (totals.first['ms'] as num?)?.toInt() ?? 0;
    final plays = (totals.first['plays'] as num?)?.toInt() ?? 0;

    final trackRows = await db.rawQuery('''
      SELECT COALESCE(title, '$unknownLabel') AS label, artist AS subtitle,
             COUNT(*) AS value,
             (SELECT cover_path FROM tracks t WHERE t.title = play_history.title
                AND COALESCE(t.artist,'') = COALESCE(play_history.artist,'') LIMIT 1) AS cover_path
      FROM play_history WHERE counted = 1 AND $range
      GROUP BY title, artist ORDER BY value DESC, label COLLATE NOCASE LIMIT 10
    ''', args);
    final artistRows = await db.rawQuery('''
      SELECT COALESCE(artist, '$unknownLabel') AS label, SUM(listened_ms) AS value,
             (SELECT cover_path FROM tracks t WHERE COALESCE(t.artist,'') = COALESCE(play_history.artist,'')
                AND t.cover_path IS NOT NULL LIMIT 1) AS cover_path
      FROM play_history WHERE $range
      GROUP BY artist ORDER BY value DESC, label COLLATE NOCASE LIMIT 10
    ''', args);
    final dayRows = await db.rawQuery(
      'SELECT day, SUM(listened_ms) AS ms FROM play_history WHERE $range '
      'GROUP BY day ORDER BY ms DESC LIMIT 1',
      args,
    );
    final days = await db.rawQuery(
      'SELECT day, SUM(listened_ms) AS ms FROM play_history WHERE $range '
      'GROUP BY day ORDER BY day ASC',
      args,
    );

    RankedItem? bestMonth;
    if (period.isYear) {
      final monthRows = await db.rawQuery('''
        SELECT CAST(substr(day, 6, 2) AS INTEGER) AS m, SUM(listened_ms) AS ms
        FROM play_history WHERE $range GROUP BY m ORDER BY ms DESC LIMIT 1
      ''', args);
      if (monthRows.isNotEmpty) {
        final m = monthRows.first['m'] as int? ?? 1;
        bestMonth = RankedItem(
          label: StatsPeriod.monthNames[(m - 1).clamp(0, 11)],
          value: (monthRows.first['ms'] as num?)?.toInt() ?? 0,
        );
      }
    }

    var longest = 0;
    var current = 0;
    DateTime? previous;
    for (final row in days) {
      final day = DateTime.tryParse(row['day'] as String? ?? '');
      if (day == null) continue;
      if (previous != null && day.difference(previous).inDays == 1) {
        current += 1;
      } else {
        current = 1;
      }
      if (current > longest) longest = current;
      previous = day;
    }

    List<RankedItem> toItems(List<Map<String, Object?>> rows) => rows
        .map(
          (row) => RankedItem(
            label: row['label'] as String? ?? unknownLabel,
            subtitle: row['subtitle'] as String?,
            value: (row['value'] as num?)?.toInt() ?? 0,
            coverPath: row['cover_path'] as String?,
          ),
        )
        .toList();

    return Retrospective(
      period: period,
      totalListenedMs: totalMs,
      playCount: plays,
      topTracks: toItems(trackRows),
      topArtists: toItems(artistRows),
      bestDay: dayRows.isEmpty
          ? null
          : DayTotal(
              day: dayRows.first['day'] as String,
              listenedMs: (dayRows.first['ms'] as num?)?.toInt() ?? 0,
            ),
      longestStreakDays: longest,
      bestMonth: bestMonth,
    );
  }

  /// Months and years that actually have listening history, newest first.
  ///
  /// The retrospective only offers periods returned here, so it never shows an
  /// empty month/year just because it is recent.
  Future<List<StatsPeriod>> periodsWithHistory() async {
    final rows = await db.rawQuery(
      'SELECT DISTINCT substr(day, 1, 7) AS month FROM play_history '
      'WHERE listened_ms > 0 ORDER BY month DESC',
    );
    final periods = <StatsPeriod>{};
    for (final row in rows) {
      final parts = (row['month'] as String? ?? '').split('-');
      if (parts.length != 2) continue;
      final year = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      if (year == null || month == null || month < 1 || month > 12) continue;
      periods.add(StatsPeriod(year: year, month: month));
      periods.add(StatsPeriod(year: year));
    }
    final ordered = periods.toList()
      ..sort((a, b) => b.start.compareTo(a.start));
    return ordered;
  }

  Future<int> historyCount() async =>
      Sqflite.firstIntValue(
        await db.rawQuery('SELECT COUNT(*) FROM play_history'),
      ) ??
      0;

  // ----------------------------------------------------------------- lyrics

  Future<LyricRecord?> lyrics(int trackId) async {
    final rows = await db.query(
      'lyrics',
      where: 'track_id = ?',
      whereArgs: [trackId],
      limit: 1,
    );
    return rows.isEmpty ? null : LyricRecord.fromRow(rows.first);
  }

  Future<void> saveLyrics({
    required int trackId,
    required String content,
    required bool isSynced,
    required String source,
  }) async {
    final existing = await lyrics(trackId);
    if (existing != null && existing.isManual && source != 'manual') return;
    await db.insert('lyrics', {
      'track_id': trackId,
      'content': content,
      'is_synced': isSynced ? 1 : 0,
      'source': source,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteLyrics(int trackId) =>
      db.delete('lyrics', where: 'track_id = ?', whereArgs: [trackId]);

  // --------------------------------------------------------------- settings

  Future<String?> setting(String key) async {
    final rows = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String value) => db.insert('settings', {
    'key': key,
    'value': value,
  }, conflictAlgorithm: ConflictAlgorithm.replace);
}
