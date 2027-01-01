-- Dream Music Production Migration 004:
-- 1. Schema migration tracking table
-- 2. PostgreSQL Vietnamese accent-insensitive Full-Text / Trigram GIN search
-- 3. P0 Auth (role, email_verified, otp_challenges) & MoMo Dual Payment columns
-- 4. P1 Listen Together Room collaborative control flag

CREATE TABLE IF NOT EXISTS schema_migrations (
  version TEXT PRIMARY KEY,
  description TEXT NOT NULL DEFAULT '',
  applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Enable PostgreSQL extensions for accent-insensitive fast fuzzy & prefix search
CREATE EXTENSION IF NOT EXISTS unaccent;
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- Immutable wrapper around unaccent() so it can be indexed by GIN trigram indexes
CREATE OR REPLACE FUNCTION dream_unaccent(text)
RETURNS text
LANGUAGE sql
IMMUTABLE
PARALLEL SAFE
STRICT
AS $$
  SELECT public.unaccent('public.unaccent', $1);
$$;

-- User wallpapers & external catalog cache (ensured in SQL migrations before GIN indexes)
CREATE TABLE IF NOT EXISTS user_wallpapers (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  media_type TEXT NOT NULL DEFAULT 'image',
  mime_type TEXT NOT NULL,
  file_path TEXT NOT NULL,
  file_size_bytes BIGINT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_user_wallpapers_user_created
  ON user_wallpapers (user_id, created_at DESC);

CREATE TABLE IF NOT EXISTS user_wallpaper_settings (
  user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  active_wallpaper_id TEXT NOT NULL DEFAULT 'none',
  tone TEXT NOT NULL DEFAULT 'obsidian',
  fit_mode TEXT NOT NULL DEFAULT 'cover',
  motion_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  dim_opacity DOUBLE PRECISION NOT NULL DEFAULT 0.14,
  blur_sigma DOUBLE PRECISION NOT NULL DEFAULT 0.0,
  glass_opacity DOUBLE PRECISION NOT NULL DEFAULT 0.42,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS external_tracks_cache (
  id TEXT PRIMARY KEY,
  source_type TEXT NOT NULL DEFAULT 'spotify',
  title TEXT NOT NULL,
  artist_id TEXT NOT NULL DEFAULT '',
  artist_name TEXT NOT NULL,
  album_id TEXT NOT NULL DEFAULT '',
  album_title TEXT NOT NULL DEFAULT '',
  duration_ms INT NOT NULL DEFAULT 180000,
  cover_url TEXT NOT NULL DEFAULT '',
  genre_slug TEXT NOT NULL DEFAULT 'v-pop',
  external_stream_url TEXT NOT NULL DEFAULT '',
  external_url TEXT NOT NULL DEFAULT '',
  popularity INT NOT NULL DEFAULT 0,
  synced_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_external_tracks_cache_source
  ON external_tracks_cache (source_type, synced_at DESC);

-- P0: Auth role, email verification & OTP challenges
ALTER TABLE users ADD COLUMN IF NOT EXISTS role TEXT NOT NULL DEFAULT 'user';
ALTER TABLE users ADD COLUMN IF NOT EXISTS email_verified BOOLEAN NOT NULL DEFAULT FALSE;

CREATE TABLE IF NOT EXISTS otp_challenges (
  id TEXT PRIMARY KEY,
  email TEXT NOT NULL,
  purpose TEXT NOT NULL,
  code_hash TEXT NOT NULL,
  consumed BOOLEAN NOT NULL DEFAULT FALSE,
  expires_at TIMESTAMPTZ NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_otp_challenges_email_purpose
  ON otp_challenges (LOWER(email), purpose, created_at DESC);

-- P0: MoMo Dual Payment & order review columns
ALTER TABLE payment_orders ADD COLUMN IF NOT EXISTS bank_name TEXT NOT NULL DEFAULT '';
ALTER TABLE payment_orders ADD COLUMN IF NOT EXISTS account_number TEXT NOT NULL DEFAULT '';
ALTER TABLE payment_orders ADD COLUMN IF NOT EXISTS account_name TEXT NOT NULL DEFAULT '';
ALTER TABLE payment_orders ADD COLUMN IF NOT EXISTS transfer_content TEXT NOT NULL DEFAULT '';
ALTER TABLE payment_orders ADD COLUMN IF NOT EXISTS proof_reference TEXT NOT NULL DEFAULT '';
ALTER TABLE payment_orders ADD COLUMN IF NOT EXISTS proof_note TEXT NOT NULL DEFAULT '';
ALTER TABLE payment_orders ADD COLUMN IF NOT EXISTS proof_image_path TEXT NOT NULL DEFAULT '';
ALTER TABLE payment_orders ADD COLUMN IF NOT EXISTS reviewed_by TEXT NOT NULL DEFAULT '';
ALTER TABLE payment_orders ADD COLUMN IF NOT EXISTS reviewed_at TIMESTAMPTZ;
ALTER TABLE payment_orders ADD COLUMN IF NOT EXISTS review_note TEXT NOT NULL DEFAULT '';

ALTER TABLE payment_orders DROP CONSTRAINT IF EXISTS payment_orders_status_check;
ALTER TABLE payment_orders ADD CONSTRAINT payment_orders_status_check
  CHECK (status IN ('pending', 'awaiting_review', 'paid', 'rejected', 'expired', 'cancelled'));

CREATE TABLE IF NOT EXISTS momo_payment_config (
  id TEXT PRIMARY KEY DEFAULT 'default',
  mode TEXT NOT NULL DEFAULT 'personal_qr',
  wallet_name TEXT NOT NULL DEFAULT 'DREAM MUSIC',
  wallet_phone TEXT NOT NULL DEFAULT '0900000000',
  instructions TEXT NOT NULL DEFAULT 'Mở ứng dụng MoMo -> Quét mã QR -> Nhập đúng số tiền và nội dung chuyển khoản -> Bấm "Tôi đã chuyển khoản".',
  has_custom_qr_image BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- P1: Listen Together collaborative control
ALTER TABLE listening_rooms
  ADD COLUMN IF NOT EXISTS allow_member_control BOOLEAN NOT NULL DEFAULT FALSE;

-- P1: GIN Trigram indexes on Vietnamese accent-folded titles & artists
CREATE INDEX IF NOT EXISTS idx_tracks_trgm_unaccent
  ON tracks USING GIN (dream_unaccent(LOWER(title || ' ' || artist_name || ' ' || album_title)) gin_trgm_ops);

CREATE INDEX IF NOT EXISTS idx_external_tracks_trgm_unaccent
  ON external_tracks_cache USING GIN (dream_unaccent(LOWER(title || ' ' || artist_name || ' ' || album_title)) gin_trgm_ops);

INSERT INTO schema_migrations (version, description)
VALUES ('004_production_fts_and_p0_p1', 'Postgres unaccent+pg_trgm GIN indexes, P0 Auth/MoMo, P1 Room controls')
ON CONFLICT (version) DO NOTHING;
