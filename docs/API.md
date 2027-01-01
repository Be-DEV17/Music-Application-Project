# Tài liệu REST & WebSocket API — Dream Music (`/api/v1/*`, `/ws/*`, `/metrics`)

> **Đặc tả chuẩn OpenAPI 3.0.3:** xem **[docs/openapi.yaml](openapi.yaml)** • **Kiến trúc & ADRs:** xem **[docs/ARCHITECTURE.md](ARCHITECTURE.md)**

Toàn bộ API nội bộ được định nghĩa tại [`apps/server/lib/src/routes/api_router.dart`](../apps/server/lib/src/routes/api_router.dart) — bao gồm các nhóm nâng cấp mới nhất:
- **Observability & Runtime Config:** `GET /health`, `GET /metrics` (Prometheus 0.0.4), `GET /api/v1/config/public`
- **Auth v2 (PBKDF2 + Rate Limit + Google OAuth 2.0 + OTP):** `POST /api/v1/auth/google`, `GET /api/v1/auth/google/start`, `GET /api/v1/auth/google/callback`, `POST /api/v1/auth/forgot-password`, `POST /api/v1/auth/reset-password`, `POST /api/v1/auth/verify-email/request|confirm`
- **Real-Time Listen Together WebSocket & Room CRUD:** `GET /ws/rooms/<roomId>?token=...`, `PATCH /api/v1/rooms/<roomId>`, `DELETE /api/v1/rooms/<roomId>`
- **Adaptive Media Streaming:** `GET /api/v1/tracks/<id>/stream?quality=standard|high|lossless` (trả trực tiếp **AWS SigV4 Presigned URL** khi `STORAGE_DRIVER=s3` hoặc Byte-Range 206 với biến thể **FFmpeg `-14 LUFS`**)
- **Feature Flags (Personalized Mode):** Các nhóm route `/api/v1/subscriptions/*` và `/api/v1/admin/*` được **ẩn mặc định** (`ENABLE_BILLING=false`, `ENABLE_ADMIN_DASHBOARD=false`) và vẫn giữ nguyên mã nguồn để bật lại bất cứ lúc nào qua `.env`.

---

## Quy ước chung

- **Base URL:**
  - Local HTTPS (Caddy 2 Single-Origin): `https://localhost`
  - Cloudflare Tunnel không dây: `https://<sub-domain>.trycloudflare.com`
  - Local HTTP nội bộ (dev / `adb reverse`): `http://localhost:8080`
- **Định dạng phản hồi JSON chuẩn:**
  ```json
  {
    "success": true,
    "data": {},
    "error": null
  }
  ```
  Khi lỗi (`4xx`/`5xx`):
  ```json
  {
    "success": false,
    "data": null,
    "error": {
      "code": "ERROR_CODE",
      "message": "Mô tả lỗi"
    }
  }
  ```
- **Xác thực:** Truyền header `Authorization: Bearer <accessToken>` (riêng stream/tải audio `/audio` và `/download` hỗ trợ thêm query `?token=<accessToken>` cho trình phát media).

---

## 1. Hệ thống & Phân phối App OTA (`3` endpoints)

| Method | Endpoint | Xác thực | Chức năng |
| :--- | :--- | :--- | :--- |
| `GET` | `/health` | Public | Kiểm tra trạng thái hoạt động của `dream-music-server` |
| `GET` | `/api/v1/app/android-info` | Public | Kiểm tra file APK Android không dây (`available`, `sizeBytes`, `downloadUrl`) |
| `GET` | `/api/v1/app/android.apk` | Public | Tải trực tiếp file `dream-music.apk` (`application/vnd.android.package-archive`) |

---

## 2. Xác thực & Quản lý Phiên (`6` endpoints)

| Method | Endpoint | Xác thực | Chức năng |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/auth/register` | Public | Đăng ký tài khoản mới + trả `accessToken` & `refreshToken` |
| `POST` | `/api/v1/auth/login` | Public | Đăng nhập bằng email & mật khẩu |
| `POST` | `/api/v1/auth/refresh` | Refresh Token | Xoay vòng refresh token & cấp mới JWT |
| `POST` | `/api/v1/auth/logout` | Optional JWT | Đăng xuất & thu hồi phiên hiện tại |
| `GET` | `/api/v1/auth/sessions` | Bearer JWT | Liệt kê các phiên đăng nhập đang hoạt động trong DB |
| `DELETE` | `/api/v1/auth/sessions` | Bearer JWT | Thu hồi toàn bộ phiên đăng nhập trên mọi thiết bị |

---

## 3. Người dùng, Hồ sơ & Cài đặt (`7` endpoints)

| Method | Endpoint | Xác thực | Chức năng |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/users/me` | Bearer JWT | Lấy thông tin tài khoản hiện tại & thống kê |
| `PATCH` | `/api/v1/users/me` | Bearer JWT | Cập nhật `displayName`, `handle`, `avatarUrl` |
| `PATCH` | `/api/v1/users/me/password` | Bearer JWT | Đổi mật khẩu tài khoản |
| `GET` | `/api/v1/users/me/settings` | Bearer JWT | Lấy cài đặt phát nhạc (`audioQuality`, `sleepTimerMinutes`, ...) |
| `PATCH` | `/api/v1/users/me/settings` | Bearer JWT | Lưu cài đặt chất lượng âm thanh, hẹn giờ tắt nhạc |
| `GET` | `/api/v1/users/me/insights` | Bearer JWT | Thống kê **Dream Wrapped** (`?days=30`: tổng phút nghe, lượt nghe, Top nghệ sĩ, Top bài hát, khung giờ nghe nhiều nhất) |
| `GET` | `/api/v1/users/<targetUserId>/profile` | Optional JWT | Xem hồ sơ công khai & danh sách nhạc Public của 1 user |

---

## 4. Gói cước Dream.plus & Thanh toán VietQR (`7` endpoints)

| Method | Endpoint | Xác thực | Chức năng |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/subscriptions/plans` | Public | Danh sách gói Free / Dream.plus (tháng / năm) |
| `POST` | `/api/v1/subscriptions/checkout` | Bearer JWT | Nâng cấp gói Dream.plus trực tiếp |
| `POST` | `/api/v1/subscriptions/cancel` | Bearer JWT | Hủy gói Dream.plus về Free |
| `POST` | `/api/v1/subscriptions/qr-orders` | Bearer JWT | Tạo đơn thanh toán VietQR |
| `GET` | `/api/v1/subscriptions/qr-orders/<orderId>` | Bearer JWT | Tra cứu trạng thái đơn QR |
| `POST` | `/api/v1/subscriptions/qr-orders/<orderId>/confirm` | Bearer JWT | Xác nhận thanh toán đơn QR & kích hoạt Plus |
| `POST` | `/api/v1/subscriptions/qr-orders/<orderId>/cancel` | Bearer JWT | Hủy đơn QR đang chờ |

---

## 5. Khám phá (Discover), Kho Toàn cầu & Thông báo (`7` endpoints)

| Method | Endpoint | Xác thực | Chức năng |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/discover` | Optional JWT | Trang Khám phá (`moods`, `heroMix`, `recentlyPlayed`, `recommendedTracks` Scoring v2, `topDownloadedTracks`, `trendingPublicTracks`, cache TTL 20s) |
| `GET` | `/api/v1/discover/moods` | Optional JWT | Lấy danh sách chip tâm trạng (`moods`) |
| `GET` | `/api/v1/discover/for-you` | Optional JWT | Danh sách `tasteMatches` theo mood |
| `GET` | `/api/v1/catalog/global` | Optional JWT | Proxy kho nhạc Jamendo CC (`query`, `tag`, `limit`, TTL cache 5 phút) |
| `POST` | `/api/v1/catalog/global/config` | Bearer JWT | Cấu hình `clientId` Jamendo từ Settings |
| `GET` | `/api/v1/notifications` | Optional JWT | Lấy danh sách thông báo của người dùng |
| `PATCH` | `/api/v1/notifications/read` | Bearer JWT | Đánh dấu đã đọc thông báo |

---

## 6. Tìm kiếm, Thể loại & Nhận diện Giai điệu (`9` endpoints)

| Method | Endpoint | Xác thực | Chức năng |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/search` | Optional JWT | Tìm kiếm bài hát & playlist theo `q` và `type` |
| `POST` | `/api/v1/search/voice` | Optional JWT | Tìm kiếm theo văn bản giọng nói (`transcript`) |
| `GET` | `/api/v1/search/recent` | Bearer JWT | Lấy lịch sử tìm kiếm gần đây |
| `POST` | `/api/v1/search/recent` | Bearer JWT | Thêm mục vào lịch sử tìm kiếm |
| `DELETE` | `/api/v1/search/recent` | Bearer JWT | Xóa toàn bộ lịch sử tìm kiếm |
| `DELETE` | `/api/v1/search/recent/<historyId>` | Bearer JWT | Xóa 1 mục lịch sử tìm kiếm |
| `GET` | `/api/v1/genres` | Public | Danh sách thể loại âm nhạc |
| `GET` | `/api/v1/genres/<slug>` | Optional JWT | Chi tiết thể loại & danh sách bài hát thuộc thể loại đó |
| `POST` | `/api/v1/recognize` | Optional JWT | Nhận diện giai điệu mẫu (`hint`) |

---

## 7. Bài hát — Upload, Streaming 206, Cover, Lyrics, Radio & Lịch sử (`16` endpoints)

| Method | Endpoint | Xác thực | Chức năng |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/tracks/upload` | Bearer JWT | Upload multipart file nhạc (`.mp3/.wav/.m4a/.aac/.flac/.ogg`, mặc định `public`) + ảnh bìa + lời `.lrc` |
| `GET` | `/api/v1/tracks/mine` | Bearer JWT | Danh sách bài hát do chính user đã tải lên |
| `GET` | `/api/v1/tracks/<trackId>` | Optional JWT | Chi tiết 1 bài hát (kiểm tra quyền Private/Public) |
| `PATCH` | `/api/v1/tracks/<trackId>` | Bearer JWT (Owner) | Sửa metadata (`title`, `artistName`, `visibility`, `genreSlug`, ...) |
| `DELETE` | `/api/v1/tracks/<trackId>` | Bearer JWT (Owner) | Xóa bài hát khỏi DB và xóa file vật lý trên ổ đĩa |
| `GET` | `/api/v1/tracks/<trackId>/stream` | Optional JWT | Lấy `streamUrl` & `downloadUrl` (chuẩn HTTPS qua `_publicOrigin`) + bitrate theo gói |
| `GET` | `/api/v1/tracks/<trackId>/audio` | Optional JWT / `?token=` | Stream âm thanh thật hỗ trợ HTTP **`206 Partial Content`** Byte-Range & `HEAD` |
| `GET` | `/api/v1/tracks/<trackId>/download` | Optional JWT / `?token=` | Tải file nhạc gốc về máy (`Content-Disposition: attachment`) + tăng `download_count` |
| `POST` | `/api/v1/tracks/<trackId>/cover` | Bearer JWT (Owner) | Upload / thay ảnh bìa bài hát (`.jpg/.png/.webp`, tối đa 5 MB) |
| `GET` | `/api/v1/tracks/<trackId>/cover` | Public | Trả ảnh bìa bài hát (`Cache-Control: public, max-age=86400`) |
| `GET` | `/api/v1/tracks/<trackId>/lyrics` | Optional JWT | Lấy danh sách câu lời bài hát đồng bộ (`timeMs`, `line`) |
| `PUT` | `/api/v1/tracks/<trackId>/lyrics` | Bearer JWT (Owner) | Cập nhật lời bài hát (hỗ trợ parse `.lrc` `[mm:ss.xx]` hoặc văn bản thường) |
| `GET` | `/api/v1/tracks/<trackId>/radio` | Optional JWT | Tạo hàng đợi Radio bài hát tương tự theo thể loại / nghệ sĩ |
| `POST` | `/api/v1/tracks/<trackId>/report` | Bearer JWT | Báo cáo bài hát vi phạm (`track_reports`) |
| `POST` | `/api/v1/tracks/<trackId>/play-events` | Bearer JWT | Ghi nhận sự kiện nghe (mốc 10s–15s+) hoặc bỏ qua (`skipped: true` tăng `skip_count`) |
| `GET` | `/api/v1/history` | Bearer JWT | Lịch sử nghe nhạc gần đây của user |

---

## 8. Nghệ sĩ, Album & Trạng thái Trình phát (`6` endpoints)

| Method | Endpoint | Xác thực | Chức năng |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/artists/<artistId>` | Optional JWT | Chi tiết nghệ sĩ, top bài hát & album |
| `POST` | `/api/v1/artists/<artistId>/follow` | Bearer JWT | Theo dõi nghệ sĩ |
| `DELETE` | `/api/v1/artists/<artistId>/follow` | Bearer JWT | Bỏ theo dõi nghệ sĩ |
| `GET` | `/api/v1/albums/<albumId>` | Optional JWT | Chi tiết album & danh sách bài hát |
| `GET` | `/api/v1/player/state` | Bearer JWT | Lấy snapshot trạng thái trình phát đã lưu |
| `PUT` | `/api/v1/player/state` | Bearer JWT | Lưu snapshot bài đang phát, vị trí `positionMs`, hàng đợi |

---

## 9. Thư viện — Yêu thích & Tải xuống (`7` endpoints)

| Method | Endpoint | Xác thực | Chức năng |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/library` | Bearer JWT | Tổng quan Thư viện (playlist, bài đã thích, bài đã tải, nghệ sĩ theo dõi) |
| `GET` | `/api/v1/library/likes` | Bearer JWT | Danh sách bài hát đã thả tim |
| `PUT` | `/api/v1/library/likes/<trackId>` | Bearer JWT | Thả tim bài hát |
| `DELETE` | `/api/v1/library/likes/<trackId>` | Bearer JWT | Bỏ thả tim bài hát |
| `GET` | `/api/v1/library/downloads` | Bearer JWT | Danh sách bài hát đã tải xuống |
| `POST` | `/api/v1/library/downloads/<trackId>/authorize` | Bearer JWT | Cấp quyền & lấy link tải về kèm ghi nhận `user_downloads` |
| `DELETE` | `/api/v1/library/downloads/<trackId>` | Bearer JWT | Gỡ bài hát khỏi danh sách đã tải |

---

## 10. Danh sách phát — Playlists (`7` endpoints)

| Method | Endpoint | Xác thực | Chức năng |
| :--- | :--- | :--- | :--- |
| `POST` | `/api/v1/playlists` | Bearer JWT | Tạo playlist cá nhân mới |
| `GET` | `/api/v1/playlists/<playlistId>` | Optional JWT | Chi tiết playlist & danh sách bài hát |
| `PATCH` | `/api/v1/playlists/<playlistId>` | Bearer JWT | Đổi tên / mô tả playlist |
| `POST` | `/api/v1/playlists/<playlistId>/tracks` | Bearer JWT | Thêm bài hát vào playlist |
| `POST` | `/api/v1/playlists/<playlistId>/download` | Bearer JWT | Đánh dấu tải toàn bộ playlist |
| `DELETE` | `/api/v1/playlists/<playlistId>/tracks/<trackId>` | Bearer JWT | Xóa 1 bài khỏi playlist |
| `DELETE` | `/api/v1/playlists/<playlistId>` | Bearer JWT | Xóa playlist |

---

## 11. Phòng Nghe Chung — Listen Together (`8` endpoints)

| Method | Endpoint | Xác thực | Chức năng |
| :--- | :--- | :--- | :--- |
| `GET` | `/api/v1/rooms` | Bearer JWT | Danh sách phòng nghe chung đang hoạt động |
| `POST` | `/api/v1/rooms` | Bearer JWT | Tạo phòng nghe chung mới (sinh mã mời `DRM...`) |
| `POST` | `/api/v1/rooms/join` | Bearer JWT | Tham gia phòng bằng mã mời `code` |
| `GET` | `/api/v1/rooms/<roomId>` | Bearer JWT | Đồng bộ trạng thái phòng (thành viên, bài đang phát, hàng đợi, tin nhắn) |
| `POST` | `/api/v1/rooms/<roomId>/leave` | Bearer JWT | Rời phòng nghe chung |
| `POST` | `/api/v1/rooms/<roomId>/queue` | Bearer JWT | Thêm bài hát Public vào hàng đợi phòng |
| `POST` | `/api/v1/rooms/<roomId>/playback` | Bearer JWT | Đồng bộ phát / tạm dừng / chuyển bài trong phòng |
| `POST` | `/api/v1/rooms/<roomId>/messages` | Bearer JWT | Gửi tin nhắn trò chuyện trong phòng |

---

## 12. API Bên Thứ Ba Đang Tích Hợp (`1` dịch vụ ngoài)

| Dịch vụ | Endpoint đích | Vai trò |
| :--- | :--- | :--- |
| **Jamendo API v3.0** ([`jamendo_catalog_service.dart`](../apps/server/lib/src/services/jamendo_catalog_service.dart)) | `GET https://api.jamendo.com/v3.0/tracks/` | Kho nhạc Creative Commons miễn phí (proxy qua `/api/v1/catalog/global`, TTL cache 5 phút) |

---

## Ví dụ kiểm tra nhanh (`curl`)

```bash
# Kiểm tra sức khỏe server qua HTTPS local
curl --ssl-no-revoke https://localhost/health

# Đăng nhập lấy accessToken
curl --ssl-no-revoke -X POST https://localhost/api/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"email":"minhanh@dreammusic.app","password":"dream2026"}'

# Lấy dữ liệu trang Khám phá
curl --ssl-no-revoke "https://localhost/api/v1/discover?mood=for_you" \
  -H "Authorization: Bearer <ACCESS_TOKEN>"
```
