# Kiến trúc Hệ thống & Quyết định Kỹ thuật — Dream Music

Tài liệu này mô tả chi tiết kiến trúc phân tầng, luồng dữ liệu lõi và các **Architecture Decision Records (ADRs)** của **Dream Music** (Personalized Multi-Platform Music Streaming System).

---

## 1. Kiến trúc Phân tầng (Layered Architecture)

Dream Music áp dụng mô hình **Layered Architecture kết hợp Repository & Adapter Pattern** để tách biệt hoàn toàn giao thức HTTP/WebSocket, nghiệp vụ, lưu trữ dữ liệu và hạ tầng media:

```mermaid
flowchart TB
  subgraph Edge["Edge Layer"]
    Caddy["Caddy 2 HTTPS Reverse Proxy\n(TLS 1.3 + HSTS + Single-Origin)"]
    CF["Cloudflare Tunnel (Optional)"]
  end

  subgraph Presentation["HTTP & WebSocket Transport Layer (apps/server)"]
    MW["Middleware Pipeline\nCORS -> Security Headers -> RequestId/Metrics/Sentry -> Rate Limiter"]
    Router["ApiRouter (REST v1 + /metrics + /health)"]
    WSHub["RoomRealtimeHub (WebSocket /ws/rooms/:id)"]
  end

  subgraph Domain["Domain & Service Layer"]
    Auth["JwtService (PBKDF2-SHA256 + HS256 JWT)\nGoogleAuthService (OAuth2 + ID Token)\nEmailService (OTP)"]
    Media["AudioTranscoderService (Async FFmpeg Worker)\nEmbeddedMetadataService (ID3/MP4 Parser)"]
    Cat["Catalog Proxies (TTL Cached + 4s Timeout)\nAudius • Deezer/iTunes • Jamendo • Spotify"]
    Obs["PrometheusMetrics • SentryReporter"]
  end

  subgraph Persistence["Data & Storage Abstraction Layer"]
    RepoIF["MusicRepository Interface"]
    PG["PostgresMusicRepository\n(Pool 10 conns + unaccent/pg_trgm GIN + TTL Discover Cache)"]
    Mem["InMemoryMusicRepository\n(Zero-dependency dev & integration tests)"]
    StoreIF["AudioFileStorage Interface"]
    LocalFS["LocalAudioFileStorage\n(HTTP 206 Byte-Range Streaming)"]
    S3["S3AudioFileStorage\n(Pure-Dart AWS SigV4 + Presigned GET URLs -> R2/S3/MinIO)"]
  end

  CF --> Caddy --> MW
  MW --> Router & WSHub
  Router --> Auth & Media & Cat & Obs & RepoIF & StoreIF
  WSHub --> RepoIF
  Media --> StoreIF
  RepoIF --> PG & Mem
  StoreIF --> LocalFS & S3
```

---

## 2. Sơ đồ Tuần tự các Luồng Kỹ thuật Cốt lõi

### 2.1 Real-Time WebSocket Listen Together & Clock-Drift Compensation
```mermaid
sequenceDiagram
  participant Host as Host Client
  participant API as Dart API + RoomRealtimeHub
  participant DB as PostgreSQL 16
  participant Member as Member Client

  Member->>API: WS Connect /ws/rooms/:id?token=JWT
  API-->>Member: room.snapshot (room + serverTimestampMs)
  Host->>API: POST /api/v1/rooms/:id/playback (trackId, positionMs, isPlaying)
  API->>DB: Verify host / allowMemberControl & persist state
  API-->>Host: 200 OK (updated room)
  API-->>Member: WS Broadcast room.playback_updated (serverTimestampMs)
  Note over Member: expectedMs = positionMs + (clientNow - serverTimestampMs)<br/>Seek only if |localPos - expectedMs| > 600ms
```

### 2.2 Upload Audio -> Async FFmpeg Transcode -> Dual Storage Streaming
```mermaid
sequenceDiagram
  participant Client as Flutter Client
  participant API as ApiRouter
  participant Worker as AudioTranscoderService (Bounded Queue)
  participant Storage as LocalFS or Cloudflare R2 / S3 (SigV4)

  Client->>API: POST /api/v1/tracks/upload (multipart stream <= 100MB)
  API->>Storage: Stream directly to disk/S3 (no full-RAM buffering)
  API->>Worker: enqueueTrack(trackId, sourcePath) [non-blocking]
  API-->>Client: 201 Created (instant response)
  Worker->>Worker: ffmpeg -af loudnorm=I=-14 -> 128k AAC & 320k MP3
  Worker->>Storage: Save _variants/{id}_standard.m4a & _high.mp3
  Client->>API: GET /api/v1/tracks/:id/stream?quality=standard
  alt STORAGE_DRIVER=s3
    API-->>Client: Direct AWS SigV4 Presigned GET URL (15 min TTL)
  else STORAGE_DRIVER=local
    API-->>Client: /api/v1/tracks/:id/audio?quality=standard (HTTP 206 Range)
  end
```

---

## 3. Architecture Decision Records (ADRs)

### ADR-001: PBKDF2-HMAC-SHA256 với Transparent Legacy Re-hash
- **Bối cảnh:** Phiên bản prototype ban đầu dùng SHA-256 với salt tĩnh, dễ tổn thương trước GPU brute-force.
- **Quyết định:** Chuyển sang `PBKDF2-HMAC-SHA256` (60.000 vòng + 16-byte `Random.secure()` salt) nhưng giữ nhánh kiểm tra ngược `sha256:` và tự re-hash trong `_login` ngay khi tài khoản cũ đăng nhập lại.
- **Đánh đổi:** Tăng nhẹ CPU (~50–80ms/login, có chủ đích chống brute-force) đổi lại bảo mật mật khẩu chuẩn production và zero-downtime migration cho user cũ.

### ADR-002: WebSocket Hub kèm Clock-Drift Compensation thay vì HTTP Polling
- **Bối cảnh:** Polling mỗi 3 giây gây lệch nhịp 2–5 giây giữa các máy nghe chung và tốn nhiều HTTP request dư thừa.
- **Quyết định:** Sử dụng `shelf_web_socket` đẩy sự kiện tức thì kèm `serverTimestampMs`, client cộng bù độ trễ và áp ngưỡng deadband `600ms` trước khi gọi `seek()`, đồng thời giữ reconnect exponential backoff (1s → 2s → 5s) + HTTP fallback.

### ADR-003: PostgreSQL `unaccent` + `pg_trgm` GIN Index kết hợp 0ms Client Incremental Search
- **Bối cảnh:** Truy vấn `ILIKE '%keyword%'` không dùng được B-Tree index và không khớp tiếng Việt không dấu (`"dung lam"` vs `"Đừng Làm"`).
- **Quyết định:** Tạo hàm immutable `dream_unaccent()` + **GIN Trigram Index** (`004_production_fts_and_p0_p1.sql`) ở tầng PostgreSQL, kết hợp bộ lọc 0ms bỏ dấu tiếng Việt ở phía client + debounce 180ms gọi backend.

### ADR-004: Dual Storage Adapter (`STORAGE_DRIVER=local|s3`) với Pure-Dart AWS SigV4
- **Bối cảnh:** Lưu file audio/video trực tiếp lên ổ cứng VPS gây nghẽn băng thông API và khó scale ngang.
- **Quyết định:** Giữ `LocalAudioFileStorage` làm mặc định cực nhẹ khi dev/self-host, đồng thời cung cấp `S3AudioFileStorage` (tự ký AWS SigV4 + Presigned GET URL 15 phút) tương thích Cloudflare R2 / AWS S3 / MinIO chỉ bằng biến môi trường `.env`.

### ADR-005: Bounded Async FFmpeg Transcode Queue với Graceful Degradation
- **Bối cảnh:** Nén audio đồng bộ trong HTTP upload sẽ khiến request timeout với file FLAC/WAV lớn.
- **Quyết định:** Trả `201 Created` ngay sau khi lưu file gốc, đẩy công việc chuyển mã (`128kbps AAC`, `320kbps MP3`, chuẩn hóa âm lượng `-14 LUFS`) vào hàng đợi nền giới hạn concurrency (`maxConcurrentJobs = 2`), tự động fallback phát file gốc nếu môi trường dev chưa cài `ffmpeg`.

### ADR-006: Feature-Flagged Optional Modules (`ENABLE_BILLING`, `ENABLE_ADMIN_DASHBOARD`)
- **Bối cảnh:** Định hướng sản phẩm tập trung 100% trải nghiệm cá nhân hóa miễn phí, nhưng vẫn muốn bảo toàn thiết kế thanh toán & quản trị để có thể tái kích hoạt khi mở rộng thương mại.
- **Quyết định:** Kiểm soát qua biến môi trường (`false` mặc định) tại router & `/api/v1/config/public`, mở khóa mặc định 100 MB upload, Offline Vault không giới hạn và chất lượng Lossless cho mọi người dùng.
