# Nhật ký Chức năng Đã Hoàn thiện Theo Ngày — Dream Music

Tài liệu này tổng hợp toàn bộ các chức năng, tối ưu hệ thống và hạ tầng đã được triển khai trên dự án **Dream Music**, sắp xếp theo từng ngày phát triển (từ mới nhất đến cũ nhất).

---

## 2026-12-17 — Dream Wrapped, Đọc Tag/Cover MP3 Tự động, Adaptive Player & Tài liệu API

- **Tự động đọc Metadata & Ảnh bìa nhúng khi Upload ([embedded_metadata_service.dart](../apps/server/lib/src/services/embedded_metadata_service.dart), [api_router.dart](../apps/server/lib/src/routes/api_router.dart)):**
  - Tích hợp thư viện pure Dart `audio_metadata_reader` trên backend để tự tách thẻ **ID3v2 / Vorbis / MP4** (`title`, `artist`, `album`, `durationMs`), **ảnh bìa nhúng (APIC)** và **lời bài hát nhúng** ngay khi user upload file nhạc mà không cần nhập tay.
- **Dream Wrapped — Thống kê Gu Âm nhạc Cá nhân ([wrapped_screen.dart](../apps/mobile/lib/screens/wrapped_screen.dart), [profile_screen.dart](../apps/mobile/lib/screens/profile_screen.dart)):**
  - Mở endpoint mới `GET /api/v1/users/me/insights?days=30` (hỗ trợ chọn kỳ `7 ngày` / `30 ngày` / `Tất cả`).
  - Màn hình **Dream Wrapped** hiển thị tổng số phút nghe, tổng lượt phát, thể loại gu nhất, khung giờ nghe nhiều nhất, Top nghệ sĩ, và Top bài hát kèm nút **Phát Top Mix**.
- **Nền Trình phát Biến đổi Theo Bài hát (Adaptive Ambient Player — [dream_artwork.dart](../apps/mobile/lib/widgets/dream_artwork.dart), [full_player_sheet.dart](../apps/mobile/lib/widgets/full_player_sheet.dart), [mini_player_bar.dart](../apps/mobile/lib/widgets/mini_player_bar.dart)):**
  - Chuyển đổi mượt màu nền gradient trên `FullPlayerSheet` và `MiniPlayerBar` theo từng bài hát đang phát (`AnimatedContainer`).
- **Tài liệu hóa hệ thống ([docs/API.md](API.md), [README.md](../README.md), [docs/CHANGELOG_BY_DATE.md](CHANGELOG_BY_DATE.md)):**
  - Tổng hợp đầy đủ toàn bộ **83 REST API nội bộ** + **1 API bên thứ ba (Jamendo v3.0)** vào `docs/API.md` và cập nhật `README.md` theo kiến trúc HTTPS/Tunnel mới.

---

## 2026-12-16 — Sửa lỗi Cloudflare Quick Tunnel tự đọc link mới nhất

- **Sửa lỗi lấy link tunnel cũ (`NXDOMAIN`) trong [scripts/start-tunnel.ps1](../scripts/start-tunnel.ps1):**
  - Đọc log `dream_tunnel` theo đúng thời điểm khởi động gần nhất (`docker logs --since <StartedAt>`), luôn lấy URL mới nhất, và tự kiểm tra DNS + `HTTPS /health` trả `200 OK` trước khi in thông báo sẵn sàng.

---

## 2026-12-10 — Chuyển đổi HTTPS Single-Origin, Dùng Điện thoại Không Dây (Cloudflare Tunnel + APK OTA + PWA)

- **Hạ tầng HTTPS Single-Origin với Caddy 2 ([infra/caddy/Caddyfile](../infra/caddy/Caddyfile), [docker-compose.yml](../docker-compose.yml), [.env.example](../.env.example)):**
  - Gom Flutter Web (`/`) và Dart API (`/api/*`, `/health`) về 1 origin HTTPS (`:443` TCP/UDP HTTP/3 + `:80` redirect `308`), hỗ trợ upload `120MB`, tắt buffer cho audio byte-range `206`, và gắn header bảo mật `HSTS`, `nosniff`, `SAMEORIGIN`.
  - Backend thêm `_publicOrigin(Request req)` chống lỗi Mixed Content, `securityHeadersMiddleware`, `CORS_ALLOWED_ORIGINS` và tùy chọn Native TLS (`TLS_CERT_PATH` / `TLS_KEY_PATH`).
  - Android gỡ `usesCleartextTraffic="true"` toàn cục, chuyển sang [network_security_config.xml](../apps/mobile/android/app/src/main/res/xml/network_security_config.xml).
- **Chạy App trên Điện thoại Không Cần Dây Type-C:**
  - Thêm cổng tunnel `:8081` trên Caddy, tích hợp profile `tunnel` & `tunnel-named` (`cloudflare/cloudflared`) vào `docker-compose.yml` và tạo script 1 chạm `scripts/start-tunnel.ps1`.
  - Mở 2 endpoint tải App Android không dây OTA (`GET /api/v1/app/android-info`, `GET /api/v1/app/android.apk`) + nút **Tải App Android (.apk)** trên Web + nút **Kiểm tra kết nối** (`checkServerHealth`) trong `AuthScreen` & `SettingsScreen`.
  - Nâng cấp **PWA** (`manifest.json`, `index.html`) tràn viền full-screen cho Android & iOS và build bản Release `dist/dream-music.apk`.

---

## 2026-12-09 — Trình phát 5 Nút Chuẩn Spotify, Kéo Lên/Xuống & Tối ưu Hiệu năng Trang Khám phá

- **Trình phát 5 nút & Cử chỉ kéo 2 chiều ([full_player_sheet.dart](../apps/mobile/lib/widgets/full_player_sheet.dart), [mini_player_bar.dart](../apps/mobile/lib/widgets/mini_player_bar.dart), [dream_app_controller.dart](../apps/mobile/lib/state/dream_app_controller.dart)):**
  - Nâng cấp hàng điều khiển thành 5 nút: `Shuffle` — `Previous` (thông minh >3s tua về 0:00) — `Play/Pause` — `Next` — `Repeat` (`off` / `all` / `one`), nối `completedStream` tự chuyển/lặp bài khi hết nhạc và lưu bền vững qua `SharedPreferences`.
  - Thay thế hoàn toàn nút mũi tên kéo xuống bằng thao tác **kéo lên/xuống mượt theo ngón tay** (kéo lên từ MiniPlayer mở chi tiết bài hát → kéo lên tiếp mở Lyrics → kéo xuống thu gọn Lyrics → kéo xuống tiếp đóng trình phát).
  - Bổ sung **Hàng đợi phát (`Up Next / Queue Sheet`)** cho phép kéo thả sắp xếp (`ReorderableListView`), xóa bài chờ, và **Preload Stream URL** bài kế tiếp ở mốc 80%.
- **Tối ưu Trang Khám phá & Backend:**
  - Backend gộp 3 query `tracks` trong `getDiscover()` thành 1, chạy song song bằng `Future.wait(...)`, thêm cache TTL 20s tự invalidate và thuật toán **Scoring v2** (phạt `skip_count`, cộng điểm tươi mới, đa dạng hóa nghệ sĩ liên tiếp).
  - Mobile chuyển `DiscoverScreen` sang `CustomScrollView` + `SliverList.builder` + `RepaintBoundary` + `memCacheWidth`/`memCacheHeight`, giữ nguyên vị trí cuộn giữa các tab, thêm Refresh Cooldown 15s và Client Mood Cache.

---

## 2026-12-07 — Discover Chuẩn Thị trường, Thanh Điều hướng Bo tròn & Upload Public + Cover/Lyrics

- **Database & API ([003_discover_production.sql](../db/migrations/003_discover_production.sql)):** Thêm bảng `track_reports`, cột `download_count`, `skip_count`, `source_type`, `external_stream_url` và 3 index tối ưu; thêm `trendingPublicTracks` cho Cold-Start cộng đồng, `POST/GET /cover`, `PUT /lyrics`, `GET /radio`, `POST /report`.
- **UI/UX mới:** Thanh điều hướng dưới bo tròn nổi (`rounded_bottom_nav_bar`), mặc định Upload chế độ `Public` kèm chọn ảnh bìa & nhập lời `.lrc`, `TrackActionSheet` (`⋮`), `CachedNetworkImage`, Skeleton loading, và theo dõi play/skip telemetry.

---

## 2026-12-06 — Speed Dial Discover, Settings Sáng/Tối & Tối ưu Chặng 1

- **Trang Khám phá Speed Dial & Cá nhân hóa:** Lưới ảnh bìa Hero nghiêng `-12°`, mục *Phát gần đây*, *Thể loại nhạc*, *Đề xuất cho bạn*, *Tải xuống nhiều nhất* theo từng user.
- **Settings & Chế độ Sáng / Tối (`Neo Cream` / `Midnight Lime`):** Thêm [settings_screen.dart](../apps/mobile/lib/screens/settings_screen.dart), ẩn khung nhập Jamendo API Key vào Settings, lưu phiên đăng nhập tự động refresh token, tách `positionMsNotifier`, Sleep Timer đếm ngược thật, phát nhạc nền Android (`just_audio_background`), Jamendo TTL cache 5 phút và streaming upload ra đĩa trên server.

---

## 2026-12-05 — Nhạc Thật Theo Từng User, Nghe Chung (Listen Together), Jamendo CC & VietQR

- Xóa sạch dữ liệu mẫu; xây dựng hệ thống lưu trữ file âm thanh thật theo user, upload multipart, HTTP `206 Partial Content` Range streaming, tải file gốc, phát nhạc thật bằng `just_audio`, quản lý phiên `user_sessions` trong PostgreSQL.
- Xây dựng Thư viện tương tác (Yêu thích, Tải xuống, Playlist), trang **Nghe chung** (tạo/vào phòng theo mã mời, hàng đợi Public, chat), hồ sơ Public/Private, **Tài khoản & Bảo mật**, thanh toán **Dream.plus VietQR**, và tích hợp kho nhạc **Jamendo CC v3.0**.

---

## 2026-12-04 — Khởi tạo Kiến trúc Dự án Dream Music

- Khởi tạo monorepo Flutter (`apps/mobile`) + Dart Shelf HTTP Server (`apps/server`) + PostgreSQL 16 (`db/migrations/001_init.sql`, `002_seed.sql`) + Docker Compose (`docker-compose.yml`).
