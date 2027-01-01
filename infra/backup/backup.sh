#!/usr/bin/env sh
# Automated daily PostgreSQL backup with 14-day local retention and optional S3/R2 upload.
set -eu

BACKUP_DIR="${BACKUP_DIR:-/backups/postgres}"
RETENTION_DAYS="${RETENTION_DAYS:-14}"
DATABASE_URL="${DATABASE_URL:-postgres://dream:dream_secret_password@postgres:5432/dream_music?sslmode=disable}"
TIMESTAMP="$(date -u +%Y%m%d_%H%M%SZ)"
OUT_FILE="${BACKUP_DIR}/dream_music_${TIMESTAMP}.sql.gz"

mkdir -p "$BACKUP_DIR"

echo "[backup] Dumping PostgreSQL -> ${OUT_FILE}"
pg_dump "$DATABASE_URL" --clean --if-exists --no-owner | gzip -9 > "$OUT_FILE"

if [ ! -s "$OUT_FILE" ]; then
  echo "[backup] ERROR: Backup file is empty!" >&2
  rm -f "$OUT_FILE"
  exit 1
fi

echo "[backup] Completed ($(du -h "$OUT_FILE" | awk '{print $1}'))"

# Optional off-site sync to Cloudflare R2 / S3 when aws-cli is installed and configured
if [ -n "${S3_BACKUP_BUCKET:-}" ] && command -v aws >/dev/null 2>&1; then
  ENDPOINT_ARGS=""
  if [ -n "${S3_ENDPOINT:-}" ]; then
    ENDPOINT_ARGS="--endpoint-url ${S3_ENDPOINT}"
  fi
  echo "[backup] Uploading to s3://${S3_BACKUP_BUCKET}/postgres/$(basename "$OUT_FILE")"
  aws s3 cp "$OUT_FILE" "s3://${S3_BACKUP_BUCKET}/postgres/$(basename "$OUT_FILE")" $ENDPOINT_ARGS
fi

# Retain last RETENTION_DAYS backups
find "$BACKUP_DIR" -type f -name "dream_music_*.sql.gz" -mtime +"$RETENTION_DAYS" -delete
echo "[backup] Rotation complete (retention: ${RETENTION_DAYS} days)"
