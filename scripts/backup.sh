#!/bin/sh
set -eu
umask 077

BACKUP_DIR="${BACKUP_DIR:-./backups}"
RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-14}"
TIMESTAMP="$(date -u +%Y%m%d_%H%M%S)"
BACKUP_FILE="$BACKUP_DIR/pcb_backup_${TIMESTAMP}.sql.gz"

mkdir -p "$BACKUP_DIR"
STAGING_DIR=$(mktemp -d "$BACKUP_DIR/.pcb_backup.XXXXXXXX")
RAW_FILE="$STAGING_DIR/dump.sql"
TEMP_FILE="$STAGING_DIR/dump.sql.gz"
trap 'rm -f "$RAW_FILE" "$TEMP_FILE"; rmdir "$STAGING_DIR"' EXIT
trap 'exit 1' HUP INT TERM

# Separate POSIX commands ensure a partial pg_dump can never be published
# merely because gzip compressed its output successfully.
docker compose exec -T postgres sh -eu -c 'pg_dump -w -U "$POSTGRES_USER" -d "$POSTGRES_DB"' > "$RAW_FILE"
if ! awk '
  { sub(/\r$/, "") }
  /^-- PostgreSQL database dump$/ && !complete { header = 1 }
  /^CREATE TABLE public\.projects \(/ && header && !complete { projects = 1 }
  /^CREATE TABLE public\.alembic_version \(/ && header && !complete { version = 1 }
  /^-- PostgreSQL database dump complete$/ { complete = 1; next }
  complete && !/^(--|[[:space:]]*|\\unrestrict [A-Za-z0-9]+)$/ { extra = 1 }
  END { exit !(header && projects && version && complete && !extra) }
' "$RAW_FILE"; then
  echo "Backup failed: pg_dump did not produce a complete PCB catalog dump." >&2
  exit 1
fi
gzip -c "$RAW_FILE" > "$TEMP_FILE"
gzip -t "$TEMP_FILE"
mv "$TEMP_FILE" "$BACKUP_FILE"
find "$BACKUP_DIR" -type f -name 'pcb_backup_*.sql.gz' -mtime "+$RETENTION_DAYS" -delete

echo "Backup created: $BACKUP_FILE"
