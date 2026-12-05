-- Dream Music App - Clean Reference & Account Seed (002_seed.sql)
-- Sample tracks, artists, albums, and mock playlists have been removed.
-- Users upload and manage their own real audio files.

INSERT INTO users (id, email, handle, display_name, avatar_url, password_hash, plan_tier)
VALUES
  ('usr_minhanh', 'minhanh@dreammusic.app', 'minhanh.mo', 'Minh Anh', 'https://picsum.photos/seed/minhanh/200/200', 'sha256:7a317a255e7f1ad3cbaf24bc39baced759f7cef6829ee9e428dd6799152c6681', 'free')
ON CONFLICT (id) DO NOTHING;

INSERT INTO user_settings (user_id, audio_quality, sleep_timer_minutes, wifi_only_download, normalize_volume)
VALUES ('usr_minhanh', 'auto', 0, TRUE, TRUE)
ON CONFLICT (user_id) DO NOTHING;

INSERT INTO moods_genres (id, slug, name, subtitle, kind, accent_color, index_label, sort_order) VALUES
  ('mood_for_you', 'for_you', 'Dành cho bạn', '', 'mood', '#121311', '', 1),
  ('mood_relax', 'relax', 'Thư giãn', '', 'mood', '#EFEFE9', '', 2),
  ('mood_focus', 'focus', 'Tập trung', '', 'mood', '#EFEFE9', '', 3),
  ('mood_energy', 'energy', 'Năng lượng', '', 'mood', '#EFEFE9', '', 4),
  ('gen_indie_viet', 'indie-viet', 'Indie Việt', 'TỰ DO & MỘNG MƠ', 'genre', '#DDF2A9', '01', 1),
  ('gen_rnb_soul', 'rnb-soul', 'R&B / Soul', 'ÊM ÁI & SÂU LẮNG', 'genre', '#DCD3F8', '02', 2),
  ('gen_vpop', 'v-pop', 'V-Pop', 'GIAI ĐIỆU QUEN THUỘC', 'genre', '#FAD7C8', '03', 3),
  ('gen_chill_lofi', 'chill-lofi', 'Chill / Lo-fi', 'THẢ LỎNG MỘT CHÚT', 'genre', '#D3ECFA', '04', 4)
ON CONFLICT (id) DO NOTHING;

INSERT INTO notifications (id, user_id, title, body, is_unread) VALUES
  ('ntf_welcome', 'usr_minhanh', 'Chào mừng đến với Dream', 'Hãy tải lên bài hát đầu tiên của bạn để bắt đầu nghe nhạc.', TRUE)
ON CONFLICT (id) DO NOTHING;
