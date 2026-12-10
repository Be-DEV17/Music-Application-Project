-- Dream Music App - Production Discover, Cover Art & Moderation (003_discover_production.sql)

ALTER TABLE tracks ADD COLUMN IF NOT EXISTS download_count INT NOT NULL DEFAULT 0;
ALTER TABLE tracks ADD COLUMN IF NOT EXISTS skip_count INT NOT NULL DEFAULT 0;
ALTER TABLE tracks ADD COLUMN IF NOT EXISTS source_type TEXT NOT NULL DEFAULT 'upload';
ALTER TABLE tracks ADD COLUMN IF NOT EXISTS external_stream_url TEXT NOT NULL DEFAULT '';
ALTER TABLE user_downloads ADD COLUMN IF NOT EXISTS download_count INT NOT NULL DEFAULT 1;

CREATE TABLE IF NOT EXISTS track_reports (
  id TEXT PRIMARY KEY,
  track_id TEXT NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reason TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_listening_history_user_time
  ON listening_history (user_id, played_at DESC);

CREATE INDEX IF NOT EXISTS idx_tracks_public_genre_created
  ON tracks (visibility, genre_slug, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_user_downloads_user_count
  ON user_downloads (user_id, download_count DESC);
