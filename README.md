# Dream — Ứng Dụng Nghe Nhạc Trực Tuyến (Flutter + Dart HTTP Server + PostgreSQL + Docker)

Dự án **Dream** (*"Âm nhạc cho mọi cảm xúc."*) được xây dựng theo kiến trúc Client–Server kết nối qua giao thức **HTTP/REST (`/api/v1/*`)**:

- **Client (`apps/mobile`):** Flutter 3.50+ / Dart 3.14 — 4 màn hình chính (`Khám phá`, `Tìm kiếm`, `Thư viện`, `Cá nhân`), thanh Mini-Player nổi, Full-Screen Player & Synced Lyrics.
- **Backend (`apps/server`):** Dart HTTP Server (`shelf` + `shelf_router` + `postgres` + JWT HMAC-SHA256 + HTTP `206 Partial Content` Range streaming).
- **Database (`db/migrations`):** PostgreSQL 16 (`001_init.sql`, `002_seed.sql`).
- **Deploy (`docker-compose.yml`):** Chạy trọn bộ PostgreSQL + Dart API Server + Flutter Web qua Docker Compose.
- **Auto CI/CD (`DEV`):** `.github/workflows/ci-dev.yml` và `scripts/test_and_push_dev.ps1`.

## Chạy bằng Docker

Trước khi chạy (nếu dùng kho nhạc toàn cầu Jamendo), sao chép `.env.example` thành `.env` và điền `JAMENDO_CLIENT_ID`:

```bash
cp .env.example .env
docker compose up --build -d
```

- API Server: `http://localhost:8080` (`GET /health`)
- Flutter Web UI: `http://localhost:3000`
- PostgreSQL: `localhost:5432` (`dream_music`)

## Chạy test & tự động cập nhật nhánh GitHub `DEV`

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\test_and_push_dev.ps1 -CommitMessage "feat: update dream music app"
```
