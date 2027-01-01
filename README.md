# Dream Music — Ứng Dụng Nghe Nhạc Trực Tuyến (Flutter + Dart HTTPS Server + PostgreSQL + Docker)

Dự án **Dream Music** (*"Âm nhạc cho mọi cảm xúc."*) là ứng dụng nghe nhạc đa nền tảng (**Web PWA · Windows Desktop App · Android APK**) chạy trên kiến trúc **HTTPS Single-Origin (Caddy 2 Reverse Proxy)** + **Dart REST API (`/api/v1/*`)** + **PostgreSQL 16**.

- **Client (`apps/mobile`):** Flutter (Android, Web PWA, Windows Desktop App tự động cập nhật) — giao diện **Dream Violet Silk** thuần **cá nhân hóa 100%** (ảnh nền tĩnh & video 1080p 60fps lưu riêng theo từng tài khoản, thẻ kính tùy chỉnh **10%–85%**, đồng bộ PostgreSQL đa thiết bị), **Tìm kiếm tức thì 0ms** không dấu + **Web Speech Voice Search**, **Offline Audio Vault** phát không cần mạng, **Nghe nhạc chung WebSocket** (< 150ms + Clock-Drift Compensation + Full Room CRUD), **Full Player 2 cột** kèm thanh tua nhạc & Lyrics đồng bộ `.lrc`, **Dream Wrapped**.
- **Backend (`apps/server`):** Dart HTTP/HTTPS & WebSocket Server (`shelf` + `shelf_router` + `shelf_web_socket` + `postgres`):
  - **Security & Auth:** **PBKDF2-HMAC-SHA256** (60k iterations + random salt + transparent legacy re-hash), rotating JWT sessions, Sliding-Window **Rate Limiter (`429`)**, **Google Email OAuth 2.0** (Authorization Code + ID Token), Email OTP reset/verify.
  - **Real-Time & Search:** WebSocket Room Hub (`/ws/rooms/:id`) + **PostgreSQL 16 `unaccent` + `pg_trgm` GIN Index** + real PostgreSQL CI integration tests.
  - **Cloud Media Pipeline:** Dual Storage Adapter **`STORAGE_DRIVER=local|s3`** (tự ký **AWS SigV4** + Presigned GET URLs cho Cloudflare R2 / AWS S3 / MinIO) + **FFmpeg Async Worker** (`-14 LUFS` loudness normalization + `128kbps AAC` & `320kbps MP3` adaptive streaming).
  - **Observability & Ops:** **Prometheus `GET /metrics`** (HTTP counters, latency histograms, active WebSockets, transcode jobs), structured JSON logs (`X-Request-Id`), optional **Sentry** hook, Automated PostgreSQL Backup (`scripts/backup-postgres.ps1`, `infra/backup/backup.sh`).
  - **Feature Flags (Personalized Mode):** Billing & Admin Dashboard được giữ nguyên mã nguồn nhưng **ẩn mặc định** (`ENABLE_BILLING=false`, `ENABLE_ADMIN_DASHBOARD=false`) để mở khóa toàn bộ tính năng miễn phí (upload 100 MB, Offline không giới hạn, Lossless).
- **Database (`db/migrations`):** PostgreSQL 16 (`001_init.sql` → `004_production_fts_and_p0_p1.sql` kèm `schema_migrations`, `unaccent`, `pg_trgm` GIN indexes).
- **Kiến trúc & ADRs (Backend Dev):** **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)**
- **Đặc tả OpenAPI 3.0.3:** **[docs/openapi.yaml](docs/openapi.yaml)**
- **Tài liệu REST API đầy đủ:** **[docs/API.md](docs/API.md)**
- **Nhật ký tính năng theo ngày:** **[docs/CHANGELOG_BY_DATE.md](docs/CHANGELOG_BY_DATE.md)**

> **Tài khoản demo có sẵn:** `minhanh@dreammusic.app` / `dream2026`

---

## 1. Cách chạy nhanh bằng Docker (Khuyên dùng)

### Bước 1 — Tạo file biến môi trường `.env`

```powershell
Copy-Item .env.example .env
```

Mở `.env` để tùy chỉnh nếu cần (chạy local giữ mặc định `APP_DOMAIN=localhost` & `CADDY_TLS_ARG=internal`):

```env
APP_DOMAIN=localhost
CADDY_TLS_ARG=internal
# Tùy chọn (Audius full bài & Deezer/iTunes chạy sẵn không cần Key):
JAMENDO_CLIENT_ID=
SPOTIFY_CLIENT_ID=
SPOTIFY_CLIENT_SECRET=
SPOTIFY_MARKET=VN
AUDIUS_API_KEY=
```

> **Lưu ý bảo mật:** Không commit API Key thật vào file `.dart` hay Git. Toàn bộ key chỉ khai báo trong `.env` (đã nằm trong `.gitignore`).

### Bước 2 — Khởi chạy toàn bộ hệ thống (PostgreSQL + API + Flutter Web + Caddy HTTPS)

```powershell
docker compose up --build -d
```

Kiểm tra trạng thái container và log:

```powershell
docker compose ps
docker logs dream_api_server --tail 30
```

Dừng hệ thống khi không dùng:

```powershell
docker compose down
```

- **Truy cập Web / Desktop App (HTTPS):** `https://localhost`
- **API trực tiếp (nội bộ / `adb reverse`):** `http://127.0.0.1:8080`
- **PostgreSQL:** `localhost:5432` · DB: `dream_music` · User: `dream` · Pass: `dream_secret_password`

---

## 2. Import Cơ Sở Dữ Liệu PostgreSQL

### Cách A — Tự động khi chạy Docker
Khi khởi tạo container `dream_postgres` lần đầu, Docker tự động mount `./db/migrations` vào `/docker-entrypoint-initdb.d` và chạy tuần tự:
1. `db/migrations/001_init.sql` (schema chính)
2. `db/migrations/002_seed.sql` (dữ liệu thể loại & tài khoản demo)
3. `db/migrations/003_discover_production.sql` (bảng lịch sử phát, đề xuất & scoring)
4. `db/migrations/004_production_fts_and_p0_p1.sql` (`schema_migrations`, `unaccent` + `pg_trgm` GIN indexes, OTP, Google OAuth & Room controls)

### Backup PostgreSQL tự động (giữ 14 ngày + tùy chọn đẩy R2/S3)

```powershell
# Windows (Docker container dream_postgres):
powershell -ExecutionPolicy Bypass -File .\scripts\backup-postgres.ps1
# Linux / Cron:
sh ./infra/backup/backup.sh
```

Khi `dream_api_server` kết nối PostgreSQL, server tự động tạo thêm các bảng mở rộng (`user_wallpapers`, `user_wallpaper_settings`, `external_tracks_cache`, `listening_rooms`, `payment_orders`...).

### Cách B — Import thủ công vào container Docker `dream_postgres`

```powershell
Get-Content .\db\migrations\001_init.sql -Raw | docker exec -i dream_postgres psql -U dream -d dream_music
Get-Content .\db\migrations\002_seed.sql -Raw | docker exec -i dream_postgres psql -U dream -d dream_music
Get-Content .\db\migrations\003_discover_production.sql -Raw | docker exec -i dream_postgres psql -U dream -d dream_music
```

### Cách C — Import vào PostgreSQL cài trực tiếp trên Windows (không dùng Docker)

```powershell
# 1. Tạo user & database (chạy bằng tài khoản postgres)
psql -U postgres -c "CREATE USER dream WITH PASSWORD 'dream_secret_password';"
psql -U postgres -c "CREATE DATABASE dream_music OWNER dream;"

# 2. Import lần lượt 3 file migration
psql -U dream -d dream_music -f .\db\migrations\001_init.sql
psql -U dream -d dream_music -f .\db\migrations\002_seed.sql
psql -U dream -d dream_music -f .\db\migrations\003_discover_production.sql
```

*(Hoặc import file backup `.sql` của bạn bằng `psql -U dream -d dream_music -f path\to\backup.sql` hoặc qua **pgAdmin 4 → Restore / Query Tool**).*

---

## 3. Chạy Backend & Frontend thủ công (KHÔNG dùng Docker)

**Yêu cầu:** Dart SDK `>= 3.6`, Flutter SDK `>= 3.24` (bật sẵn Web & Android), PostgreSQL 16 (hoặc chạy chế độ RAM `memory`).

### A. Chạy Backend (`apps/server`)

```powershell
cd apps\server
dart pub get
```

- **Chạy nhanh bằng RAM (không cần cài PostgreSQL):**

```powershell
$env:PORT="8080"
$env:DB_DRIVER="memory"
dart run bin/server.dart
```

- **Chạy kết nối PostgreSQL local:**

```powershell
$env:PORT="8080"
$env:DB_DRIVER="postgres"
$env:DATABASE_URL="postgres://dream:dream_secret_password@localhost:5432/dream_music?sslmode=disable"
$env:STORAGE_DIR="./storage/audio"
$env:RELEASES_DIR="../../dist"
dart run bin/server.dart
```

Server chạy tại `http://127.0.0.1:8080`.

### B. Chạy Frontend (`apps/mobile`)

```powershell
cd apps\mobile
flutter pub get

# Chạy trên trình duyệt Chrome (trỏ thẳng vào Backend local)
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8080

# Hoặc build bản Web Release tĩnh
flutter build web --release --dart-define=API_BASE_URL=http://127.0.0.1:8080
```

---

## 4. URL Check Health API & Kiểm Tra Hệ Thống

| Mục đích kiểm tra | URL (qua Docker HTTPS) | URL (Backend trực tiếp) |
| :--- | :--- | :--- |
| **Health Check API** | `GET https://localhost/health` | `GET http://127.0.0.1:8080/health` |
| **Trang Web / Desktop App** | `GET https://localhost/` | — |
| **Phiên bản Auto-Update Web/Desktop** | `GET https://localhost/version.json` | — |
| **Thông tin file APK Android (OTA)** | `GET https://localhost/api/v1/app/android-info` | `GET http://127.0.0.1:8080/api/v1/app/android-info` |
| **Tải trực tiếp file APK Android** | `GET https://localhost/api/v1/app/android.apk` | `GET http://127.0.0.1:8080/api/v1/app/android.apk` |
| **Kiểm tra kho V-Pop (Deezer/iTunes)** | `GET https://localhost/api/v1/catalog/charts?genre=v-pop` | `GET http://127.0.0.1:8080/api/v1/catalog/charts?genre=v-pop` |
| **Kiểm tra kho Audius (Full bài)** | `GET https://localhost/api/v1/catalog/audius?genre=all` | `GET http://127.0.0.1:8080/api/v1/catalog/audius?genre=all` |

Kiểm tra nhanh bằng PowerShell:

```powershell
curl.exe -k https://localhost/health
curl.exe -k https://localhost/version.json
curl.exe -k https://localhost/api/v1/app/android-info
```

Kết quả Health : `{"status":"ok","service":"dream-music-server",...}` (`HTTP 200`).

---

## 5. Deploy & Chia Sẻ Không Dây Bằng Cloudflare Tunnel

Cho phép mở Dream Music trên **điện thoại 4G / Wi-Fi khác mạng** với chứng chỉ **HTTPS xanh hợp lệ** mà không cần mở port modem hay cắm dây Type-C.

### Cách 1 — Quick Tunnel miễn phí 1 chạm (khuyên dùng cho demo)

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\start-tunnel.ps1
```

Hoặc chạy thủ công bằng Docker Compose:

```powershell
docker compose --profile tunnel up -d
docker logs dream_tunnel 2>&1 | Select-String "trycloudflare.com"
```

Script sẽ in ra link công khai dạng `https://<random-name>.trycloudflare.com`:
- Mở trực tiếp trên trình duyệt điện thoại hoặc cài dạng PWA (*Add to Home Screen*).
- Hoặc nhập link đó vào mục **Server** trên App Android đã cài để đồng bộ không dây từ bất kỳ đâu.

### Cách 2 — Named Tunnel với tên miền riêng cố định

1. Tạo Tunnel trong **Cloudflare Zero Trust → Networks → Tunnels**, trỏ Public Hostname tới `http://proxy:8081`.
2. Điền `CLOUDFLARE_TUNNEL_TOKEN=<token>` vào `.env`.
3. Khởi chạy:

```powershell
docker compose --profile tunnel-named up -d
```

---

## 6. Chạy Trên Máy Ảo Android (Emulator) & Điện Thoại Thật (Type-C)

### A. Chạy trực tiếp trên Máy ảo Android (Emulator)

```powershell
# 1. Xem danh sách máy ảo đã tạo trong Android Studio
flutter emulators

# 2. Khởi động máy ảo (thay <emulator_id> bằng tên máy ảo của bạn, vd: Medium_Phone_API_35)
flutter emulators --launch <emulator_id>

# 3. Kiểm tra thiết bị đã kết nối
flutter devices

# 4. Chạy app trên máy ảo (10.0.2.2 là địa chỉ trỏ về localhost của máy tính)
cd apps\mobile
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

### B. Chạy / Cài đặt trực tiếp trên Điện thoại Android qua cáp Type-C

Bật **USB Debugging (Gỡ lỗi USB)** trên điện thoại, cắm cáp Type-C vào máy tính rồi chạy:

```powershell
# Đường dẫn ADB mặc định trên Windows
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"

# 1. Kiểm tra điện thoại đã nhận
& $adb devices

# 2. Mở đường hầm cổng 8080 & 443 để điện thoại gọi trực tiếp vào server trên máy tính
& $adb reverse tcp:8080 tcp:8080
& $adb reverse tcp:443 tcp:443

# 3a. Chạy chế độ phát triển (Hot Reload) trực tiếp lên điện thoại:
cd apps\mobile
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8080

# 3b. Hoặc cài đặt bản APK Release độc lập lên điện thoại:
& $adb install -r ..\..\dist\dream-music.apk
```

---

## 7. File Tải & Cài Đặt Trên Desktop (Windows) và Android (`.apk`)

### A. Cài đặt App Desktop trên Windows (Cửa sổ độc lập + Tự động cập nhật)

- **Cách 1 — Chạy lệnh cài Shortcut tự động ra màn hình Desktop & Start Menu:**

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\install-desktop-app.ps1 -AppUrl "https://localhost"
```

  - Tạo shortcut **`Dream Music`** có biểu tượng riêng (`dist\dream-music.ico`) ngay trên **Desktop** và **Start Menu** (chạy qua `scripts\launch-dream-desktop.vbs` ở chế độ cửa sổ độc lập không thanh tab, tự cập nhật mỗi khi rebuild Web qua `version.json`).
  - Gỡ cài đặt gọn gàng:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\uninstall-desktop-app.ps1
# Thêm -ClearProfileCache nếu muốn xóa luôn cache phiên đăng nhập Desktop
```

- **Cách 2 — Tải trực tiếp từ trình duyệt Web:**
  - Mở `https://localhost` trên Edge/Chrome → bấm nút **Cài App Desktop** ở màn hình Đăng nhập (hoặc trong **Cá nhân → Cài ứng dụng trên Desktop**) để cài PWA hoặc tải tệp mở nhanh **`Dream-Music-Desktop.cmd`**.

### B. Build & Tải file cài đặt Android (`.apk`)

1. **Build file APK Release và đưa vào thư mục phát hành `dist/`:**

```powershell
cd apps\mobile
flutter build apk --release
Copy-Item -Force .\build\app\outputs\flutter-apk\app-release.apk ..\..\dist\dream-music.apk
```

2. **Tải APK trực tiếp về điện thoại (OTA):**
   - Mở `https://localhost` (hoặc link Cloudflare Tunnel) trên điện thoại → bấm nút **Tải App Android (.apk)** ngay trên màn hình Đăng nhập.
   - Hoặc truy cập trực tiếp link tải: `https://localhost/api/v1/app/android.apk` *(server tự động phục vụ file từ `dist/dream-music.apk`)*.

---

