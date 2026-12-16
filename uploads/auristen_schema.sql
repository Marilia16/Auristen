-- Auristen: esquema SQLite (versão simples)
-- Ative em toda conexão: PRAGMA foreign_keys = ON;

-- Pastas escolhidas pelo usuário.
-- Remover uma pasta apaga só as linhas do banco, nunca os arquivos.
CREATE TABLE folders (
  id           INTEGER PRIMARY KEY AUTOINCREMENT,
  path         TEXT NOT NULL UNIQUE,   -- caminho (Linux/Windows) ou URI do SAF (Android)
  added_at     INTEGER NOT NULL,       -- unix ms
  last_scan_at INTEGER
);

-- Músicas indexadas.
-- Artistas, álbuns e gêneros são consultas (GROUP BY) sobre esta tabela.
CREATE TABLE tracks (
  id           INTEGER PRIMARY KEY AUTOINCREMENT,
  folder_id    INTEGER NOT NULL REFERENCES folders(id) ON DELETE CASCADE,
  path         TEXT NOT NULL UNIQUE,
  file_size    INTEGER,
  modified_at  INTEGER,                -- usado para saber se precisa reler as tags
  format       TEXT,                   -- mp3, flac, m4a...
  duration_ms  INTEGER,
  title        TEXT,
  artist       TEXT,
  album        TEXT,
  album_artist TEXT,
  genre        TEXT,
  year         INTEGER,
  track_number INTEGER,
  cover_path   TEXT,                   -- capa extraída, salva em cache local
  is_favorite  INTEGER NOT NULL DEFAULT 0,
  is_missing   INTEGER NOT NULL DEFAULT 0,  -- arquivo sumiu da pasta (não apaga o registro)
  added_at     INTEGER NOT NULL
);
CREATE INDEX idx_tracks_artist ON tracks(artist);
CREATE INDEX idx_tracks_album  ON tracks(album, album_artist);
CREATE INDEX idx_tracks_genre  ON tracks(genre);
CREATE INDEX idx_tracks_folder ON tracks(folder_id);

-- Playlists manuais.
CREATE TABLE playlists (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  name       TEXT NOT NULL,
  cover_path TEXT,
  created_at INTEGER NOT NULL
);

CREATE TABLE playlist_tracks (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
  track_id    INTEGER NOT NULL REFERENCES tracks(id)    ON DELETE CASCADE,
  position    INTEGER NOT NULL         -- ordem; reordenar = atualizar position
);
CREATE INDEX idx_playlist_tracks ON playlist_tracks(playlist_id, position);

-- Histórico de reprodução (base das estatísticas e da retrospectiva).
-- Uma linha por sessão de escuta de uma música.
-- Guarda uma cópia dos dados da música (snapshot) para a retrospectiva
-- continuar correta mesmo se a pasta ou a música forem removidas do app.
CREATE TABLE play_history (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  track_id    INTEGER REFERENCES tracks(id) ON DELETE SET NULL,
  started_at  INTEGER NOT NULL,        -- unix ms
  day         TEXT NOT NULL,           -- 'YYYY-MM-DD' no fuso local (sequências, dia mais ouvido)
  listened_ms INTEGER NOT NULL,        -- tempo efetivamente ouvido, sem pausas
  counted     INTEGER NOT NULL DEFAULT 0,  -- 1 se ouviu >= 50% da duração
  title       TEXT,
  artist      TEXT,
  album       TEXT,
  genre       TEXT,
  duration_ms INTEGER
);
CREATE INDEX idx_history_day    ON play_history(day);
CREATE INDEX idx_history_artist ON play_history(artist);
CREATE INDEX idx_history_album  ON play_history(album);

-- Letras (cache). source = 'manual' nunca deve ser sobrescrita pela busca automática.
CREATE TABLE lyrics (
  track_id   INTEGER PRIMARY KEY REFERENCES tracks(id) ON DELETE CASCADE,
  content    TEXT NOT NULL,
  is_synced  INTEGER NOT NULL DEFAULT 0,   -- 1 se estiver em formato LRC
  source     TEXT NOT NULL CHECK (source IN ('tag', 'lrclib', 'manual')),
  updated_at INTEGER NOT NULL
);

-- Configurações simples chave/valor (ex.: 'cover_background' = 'true').
CREATE TABLE settings (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

-- Exemplos de consultas da retrospectiva (período = mês ou ano):
--
-- Tempo total ouvido:
--   SELECT SUM(listened_ms) FROM play_history WHERE day BETWEEN '2026-01-01' AND '2026-12-31';
--
-- Top 10 músicas (só reproduções concluídas):
--   SELECT title, artist, COUNT(*) AS plays FROM play_history
--   WHERE counted = 1 AND day BETWEEN ? AND ?
--   GROUP BY title, artist ORDER BY plays DESC LIMIT 10;
--
-- Top 10 artistas por tempo ouvido:
--   SELECT artist, SUM(listened_ms) AS ms FROM play_history
--   WHERE day BETWEEN ? AND ? GROUP BY artist ORDER BY ms DESC LIMIT 10;
--
-- Dia com mais tempo de reprodução:
--   SELECT day, SUM(listened_ms) AS ms FROM play_history
--   WHERE day BETWEEN ? AND ? GROUP BY day ORDER BY ms DESC LIMIT 1;
