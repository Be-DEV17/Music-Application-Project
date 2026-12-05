-- Dream Music App - Seed Data (002_seed.sql)
INSERT INTO users (id, email, handle, display_name, avatar_url, password_hash, plan_tier)
VALUES
  ('usr_minhanh', 'minhanh@dreammusic.app', 'minhanh.mo', 'Minh Anh', 'https://picsum.photos/seed/minhanh/200/200', 'sha256:7a317a255e7f1ad3cbaf24bc39baced759f7cef6829ee9e428dd6799152c6681', 'free'),
  ('usr_mo_curator', 'curator@dreammusic.app', 'mo.curator', 'mơ.', 'https://picsum.photos/seed/mocurator/200/200', 'sha256:demo_hash_curator', 'plus')
ON CONFLICT (id) DO NOTHING;

INSERT INTO user_settings (user_id, audio_quality, sleep_timer_minutes, wifi_only_download, normalize_volume)
VALUES ('usr_minhanh', 'auto', 0, TRUE, TRUE)
ON CONFLICT (user_id) DO NOTHING;

INSERT INTO artists (id, name, slug, avatar_url, verified) VALUES
  ('art_vu', 'Vũ.', 'vu', 'https://picsum.photos/seed/artvu/200/200', TRUE),
  ('art_mo', 'mơ.', 'mo', 'https://picsum.photos/seed/artmo/200/200', TRUE),
  ('art_thinhsuy', 'Thịnh Suy', 'thinh-suy', 'https://picsum.photos/seed/thinhsuy/200/200', TRUE),
  ('art_ngot', 'Ngọt', 'ngot', 'https://picsum.photos/seed/ngot/200/200', TRUE),
  ('art_tlinh', 'tlinh', 'tlinh', 'https://picsum.photos/seed/tlinh/200/200', TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO albums (id, artist_id, title, cover_url, release_date, album_type) VALUES
  ('alb_mot_van_nam', 'art_vu', 'Một Vạn Năm', 'https://picsum.photos/seed/motvannam/400/400', '2022-09-14', 'album'),
  ('alb_mo_late_night', 'art_mo', 'Trôi Giữa Thành Phố', 'https://picsum.photos/seed/latenight/400/400', '2025-11-01', 'ep'),
  ('alb_thinh_suy', 'art_thinhsuy', 'Một Đêm Say', 'https://picsum.photos/seed/motdemsay/400/400', '2020-05-10', 'single')
ON CONFLICT (id) DO NOTHING;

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

INSERT INTO tracks (id, album_id, title, duration_ms, audio_path, cover_url, lyrics_synced, play_count, mood_tags, genre_slug) VALUES
  (
    'trk_buoc_qua_mua_co_don',
    'alb_mot_van_nam',
    'Bước qua mùa cô đơn',
    278000,
    '/api/v1/tracks/trk_buoc_qua_mua_co_don/audio',
    'https://picsum.photos/seed/moonfield/400/400',
    '[{"timeMs":0,"line":"Mùa thu đi qua phố vắng..."},{"timeMs":6000,"line":"Cơn gió nhẹ lay hàng cây"},{"timeMs":12000,"line":"Bước qua mùa cô đơn cùng giai điệu quen"}]'::jsonb,
    1842900,
    ARRAY['for_you', 'relax'],
    'indie-viet'
  ),
  (
    'trk_mot_chieu_lo_dang',
    'alb_mo_late_night',
    'Một chiều lơ đãng',
    214000,
    '/api/v1/tracks/trk_mot_chieu_lo_dang/audio',
    'https://picsum.photos/seed/moonfield/400/400',
    '[{"timeMs":0,"line":"Chiều buông chậm trên mái phố"},{"timeMs":7000,"line":"Một chút indie, một trời tự do"}]'::jsonb,
    920400,
    ARRAY['for_you', 'relax', 'focus'],
    'indie-viet'
  ),
  (
    'trk_troi_giua_thanh_pho',
    'alb_mo_late_night',
    'Trôi giữa thành phố',
    236000,
    '/api/v1/tracks/trk_troi_giua_thanh_pho/audio',
    'https://picsum.photos/seed/raincar/400/400',
    '[{"timeMs":0,"line":"Ánh đèn vàng sau kính mưa"},{"timeMs":5500,"line":"Nhịp R&B êm ái trôi qua đêm dài"}]'::jsonb,
    785120,
    ARRAY['for_you', 'relax'],
    'rnb-soul'
  ),
  (
    'trk_mot_dem_say',
    'alb_thinh_suy',
    'Một đêm say',
    252000,
    '/api/v1/tracks/trk_mot_dem_say/audio',
    'https://picsum.photos/seed/motdemsay/400/400',
    '[{"timeMs":0,"line":"Khi đôi môi em còn đỏ mọng..."}]'::jsonb,
    2410000,
    ARRAY['for_you', 'energy'],
    'v-pop'
  ),
  (
    'trk_dem_trang',
    'alb_mo_late_night',
    'Những ngày dịu dàng',
    198000,
    '/api/v1/tracks/trk_dem_trang/audio',
    'https://picsum.photos/seed/purplehoodie/400/400',
    '[{"timeMs":0,"line":"Thả lỏng một chút cùng nhịp lo-fi"}]'::jsonb,
    540200,
    ARRAY['focus', 'relax'],
    'chill-lofi'
  )
ON CONFLICT (id) DO NOTHING;

INSERT INTO track_artists (track_id, artist_id) VALUES
  ('trk_buoc_qua_mua_co_don', 'art_vu'),
  ('trk_mot_chieu_lo_dang', 'art_mo'),
  ('trk_troi_giua_thanh_pho', 'art_mo'),
  ('trk_mot_dem_say', 'art_thinhsuy'),
  ('trk_dem_trang', 'art_mo')
ON CONFLICT DO NOTHING;

INSERT INTO playlists (id, owner_id, curator_name, title, description, cover_url, badge_label, genre_label, display_track_count, is_editorial, mood_slug) VALUES
  ('pl_daily_mood_01', 'usr_mo_curator', 'mơ.', 'Bật mood. Chạm cảm xúc.', 'Một chút indie, một trời tự do.', 'https://picsum.photos/seed/purplehoodie/600/400', 'BẢN PHỐI MỖI NGÀY', 'Indie Việt', 30, TRUE, 'for_you'),
  ('pl_chieu_lo_dang', 'usr_mo_curator', 'mơ.', 'Một chiều lơ đãng', 'Những bản indie nhẹ nhàng cho buổi chiều thư thả.', 'https://picsum.photos/seed/moonfield/400/400', 'INDIE VIỆT', 'Indie Việt', 24, TRUE, 'for_you'),
  ('pl_troi_giua_thanh_pho', 'usr_mo_curator', 'mơ.', 'Trôi giữa thành phố', 'R&B & Soul êm ái cho những chuyến xe đêm.', 'https://picsum.photos/seed/raincar/400/400', 'LATE NIGHT', 'R&B, Soul', 32, TRUE, 'relax'),
  ('pl_nhung_ngay_diu_dang', 'usr_minhanh', 'Của bạn', 'Những ngày dịu dàng', 'Playlist cá nhân cho những ngày chậm lại.', 'https://picsum.photos/seed/purplehoodie/400/400', '', 'Chill / Lo-fi', 18, FALSE, 'focus'),
  ('pl_di_qua_thanh_xuan', 'usr_minhanh', 'Của bạn', 'Đi qua thanh xuân', 'Ký ức thanh xuân qua từng giai điệu.', 'https://picsum.photos/seed/moonfield/400/400', '', 'V-Pop', 42, FALSE, 'energy')
ON CONFLICT (id) DO NOTHING;

INSERT INTO playlist_tracks (playlist_id, track_id, position) VALUES
  ('pl_daily_mood_01', 'trk_buoc_qua_mua_co_don', 1),
  ('pl_daily_mood_01', 'trk_mot_chieu_lo_dang', 2),
  ('pl_daily_mood_01', 'trk_troi_giua_thanh_pho', 3),
  ('pl_daily_mood_01', 'trk_mot_dem_say', 4),
  ('pl_chieu_lo_dang', 'trk_buoc_qua_mua_co_don', 1),
  ('pl_chieu_lo_dang', 'trk_mot_chieu_lo_dang', 2),
  ('pl_troi_giua_thanh_pho', 'trk_troi_giua_thanh_pho', 1),
  ('pl_troi_giua_thanh_pho', 'trk_dem_trang', 2),
  ('pl_nhung_ngay_diu_dang', 'trk_dem_trang', 1),
  ('pl_nhung_ngay_diu_dang', 'trk_mot_chieu_lo_dang', 2),
  ('pl_di_qua_thanh_xuan', 'trk_mot_dem_say', 1),
  ('pl_di_qua_thanh_xuan', 'trk_buoc_qua_mua_co_don', 2)
ON CONFLICT DO NOTHING;

INSERT INTO user_liked_tracks (user_id, track_id) VALUES
  ('usr_minhanh', 'trk_buoc_qua_mua_co_don'),
  ('usr_minhanh', 'trk_mot_chieu_lo_dang')
ON CONFLICT DO NOTHING;

INSERT INTO user_downloads (user_id, track_id, quality) VALUES
  ('usr_minhanh', 'trk_buoc_qua_mua_co_don', 'high'),
  ('usr_minhanh', 'trk_troi_giua_thanh_pho', 'high')
ON CONFLICT DO NOTHING;

INSERT INTO user_follows (user_id, artist_id) VALUES
  ('usr_minhanh', 'art_vu'),
  ('usr_minhanh', 'art_mo')
ON CONFLICT DO NOTHING;

INSERT INTO search_history (id, user_id, target_type, target_id, title, subtitle, cover_url) VALUES
  ('sh_1', 'usr_minhanh', 'playlist', 'pl_chieu_lo_dang', 'Một chiều lơ đãng', 'Playlist • mơ.', 'https://picsum.photos/seed/moonfield/400/400'),
  ('sh_2', 'usr_minhanh', 'playlist', 'pl_troi_giua_thanh_pho', 'Trôi giữa thành phố', 'Playlist • mơ.', 'https://picsum.photos/seed/raincar/400/400')
ON CONFLICT (id) DO NOTHING;

INSERT INTO notifications (id, user_id, title, body, is_unread) VALUES
  ('ntf_1', 'usr_minhanh', 'Bản phối mới hôm nay đã sẵn sàng', 'Bật mood. Chạm cảm xúc. — Tuyển tập Indie Việt dành riêng cho bạn.', TRUE),
  ('ntf_2', 'usr_minhanh', 'Vũ. vừa phát hành phiên bản acoustic', 'Nghe ngay Bước qua mùa cô đơn trên Dream.', FALSE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO player_states (user_id, current_track_id, position_ms, is_playing, queue_track_ids) VALUES
  ('usr_minhanh', 'trk_buoc_qua_mua_co_don', 42000, TRUE, '["trk_buoc_qua_mua_co_don","trk_mot_chieu_lo_dang","trk_troi_giua_thanh_pho"]'::jsonb)
ON CONFLICT (user_id) DO NOTHING;
