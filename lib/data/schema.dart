/// Database schema of Auristen.
///
/// This is a direct copy of `uploads/auristen_schema.sql` (the agreed schema),
/// plus [schemaVersion] so future migrations are explicit. Keep both in sync.
const int schemaVersion = 1;

const String schemaSql = r'''
CREATE TABLE IF NOT EXISTS folders (
  id           INTEGER PRIMARY KEY AUTOINCREMENT,
  path         TEXT NOT NULL UNIQUE,
  added_at     INTEGER NOT NULL,
  last_scan_at INTEGER
);

CREATE TABLE IF NOT EXISTS tracks (
  id           INTEGER PRIMARY KEY AUTOINCREMENT,
  folder_id    INTEGER NOT NULL REFERENCES folders(id) ON DELETE CASCADE,
  path         TEXT NOT NULL UNIQUE,
  file_size    INTEGER,
  modified_at  INTEGER,
  format       TEXT,
  duration_ms  INTEGER,
  title        TEXT,
  artist       TEXT,
  album        TEXT,
  album_artist TEXT,
  genre        TEXT,
  year         INTEGER,
  track_number INTEGER,
  cover_path   TEXT,
  is_favorite  INTEGER NOT NULL DEFAULT 0,
  is_missing   INTEGER NOT NULL DEFAULT 0,
  added_at     INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_tracks_artist ON tracks(artist);
CREATE INDEX IF NOT EXISTS idx_tracks_album  ON tracks(album, album_artist);
CREATE INDEX IF NOT EXISTS idx_tracks_genre  ON tracks(genre);
CREATE INDEX IF NOT EXISTS idx_tracks_folder ON tracks(folder_id);

CREATE TABLE IF NOT EXISTS playlists (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  name       TEXT NOT NULL,
  cover_path TEXT,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS playlist_tracks (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
  track_id    INTEGER NOT NULL REFERENCES tracks(id)    ON DELETE CASCADE,
  position    INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_playlist_tracks ON playlist_tracks(playlist_id, position);

CREATE TABLE IF NOT EXISTS play_history (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  track_id    INTEGER REFERENCES tracks(id) ON DELETE SET NULL,
  started_at  INTEGER NOT NULL,
  day         TEXT NOT NULL,
  listened_ms INTEGER NOT NULL,
  counted     INTEGER NOT NULL DEFAULT 0,
  title       TEXT,
  artist      TEXT,
  album       TEXT,
  genre       TEXT,
  duration_ms INTEGER
);
CREATE INDEX IF NOT EXISTS idx_history_day    ON play_history(day);
CREATE INDEX IF NOT EXISTS idx_history_artist ON play_history(artist);
CREATE INDEX IF NOT EXISTS idx_history_album  ON play_history(album);

CREATE TABLE IF NOT EXISTS lyrics (
  track_id   INTEGER PRIMARY KEY REFERENCES tracks(id) ON DELETE CASCADE,
  content    TEXT NOT NULL,
  is_synced  INTEGER NOT NULL DEFAULT 0,
  source     TEXT NOT NULL CHECK (source IN ('tag', 'lrclib', 'manual')),
  updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS settings (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);
''';

/// Individual statements, executed on database creation.
/// Comments are stripped so the SQL can be sent to sqlite statement by
/// statement, which `sqflite` requires.
List<String> get schemaStatements {
  final withoutComments = schemaSql
      .split('\n')
      .where((line) => !line.trimLeft().startsWith('--'))
      .join('\n');
  return withoutComments
      .split(';')
      .map((statement) => statement.trim())
      .where((statement) => statement.isNotEmpty)
      .toList(growable: false);
}
