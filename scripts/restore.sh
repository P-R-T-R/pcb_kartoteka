#!/bin/sh
set -eu
umask 077

BACKUP_FILE="${1:-}"
if [ -z "$BACKUP_FILE" ] || [ ! -f "$BACKUP_FILE" ]; then
  echo "Usage: $0 ./backups/pcb_backup_YYYYMMDD_HHMMSS.sql.gz" >&2
  exit 1
fi

STAGING_DIR=$(mktemp -d "${TMPDIR:-/tmp}/pcb_restore.XXXXXXXX")
RAW_FILE="$STAGING_DIR/dump.sql"
trap 'rm -f "$RAW_FILE"; rmdir "$STAGING_DIR"' EXIT
trap 'exit 1' HUP INT TERM

# Decompress the entire archive and verify gzip's exit status before stopping
# writers or touching the live database.
gzip -dc "$BACKUP_FILE" > "$RAW_FILE"
if ! awk '
  { sub(/\r$/, "") }
  /^-- PostgreSQL database dump$/ && !complete { header = 1 }
  /^CREATE TABLE public\.projects \(/ && header && !complete { projects = 1 }
  /^CREATE TABLE public\.alembic_version \(/ && header && !complete { version = 1 }
  /^-- PostgreSQL database dump complete$/ { complete = 1; next }
  complete && !/^(--|[[:space:]]*|\\unrestrict [A-Za-z0-9]+)$/ { extra = 1 }
  END { exit !(header && projects && version && complete && !extra) }
' "$RAW_FILE"; then
  echo "Restore rejected: expected a complete PCB catalog dump." >&2
  exit 1
fi

printf 'This replaces the current database. Type RESTORE: '
read -r CONFIRM
[ "$CONFIRM" = "RESTORE" ] || { echo "Restore cancelled"; exit 1; }

has_service() { printf '%s\n' "$1" | grep -Fxq "$2"; }
services=$(docker compose config --services)
running=$(docker compose ps --status running --services)

if grep -Eq '^GRANT .* TO pcb_audit_maintainer;' "$RAW_FILE" && ! has_service "$services" audit-role; then
  echo "Restore rejected: include the Integration API Compose configuration with audit-role for this backup." >&2
  exit 1
fi
if grep -Eq '^GRANT .* TO pcb_app_runtime;' "$RAW_FILE" && ! has_service "$services" app-role; then
  echo "Restore rejected: include the matching Compose configuration with app-role for this backup." >&2
  exit 1
fi
if has_service "$services" audit-role && ! grep -Eq '^CREATE TABLE public\.integration_api_requests \(' "$RAW_FILE"; then
  echo "Restore rejected: restore this earlier schema on its matching deployment before upgrading." >&2
  exit 1
fi

set --
for service in backend audit-maintenance activity-service; do
  if has_service "$services" "$service"; then
    set -- "$@" "$service"
  elif has_service "$running" "$service"; then
    echo "Restore rejected: include the Compose configuration for $service." >&2
    exit 1
  fi
done

# A core backup can contain ACLs for the Activity reader. Require the existing
# Activity bootstrap to have initialized that role before a destructive restore.
if grep -Eq '^GRANT .* TO pcb_activity_reader;' "$RAW_FILE"; then
  activity_role=$(docker compose exec -T postgres sh -eu -c '
    psql -X -w -U "$POSTGRES_USER" -d postgres -v ON_ERROR_STOP=1 -At \
      -c "SELECT EXISTS (SELECT FROM pg_roles WHERE rolname = '\''pcb_activity_reader'\'');"
  ')
  if [ "$activity_role" != t ]; then
    echo "Restore rejected: initialize the documented Activity role on the target first." >&2
    exit 1
  fi
fi

if [ "$#" -gt 0 ]; then
  docker compose stop "$@"
fi
if has_service "$services" app-role; then
  docker compose run -T --rm --no-deps app-role --role-only
fi
if has_service "$services" audit-role; then
  docker compose run -T --rm --no-deps audit-role --role-only
fi

docker compose exec -T postgres sh -eu -c '
  case "$POSTGRES_DB" in ""|postgres|template0|template1|*[!A-Za-z0-9_]*) echo "Unsafe database identifier" >&2; exit 1;; esac
  case "$POSTGRES_USER" in ""|*[!A-Za-z0-9_]*) echo "Unsafe database owner identifier" >&2; exit 1;; esac
  psql -X -w -U "$POSTGRES_USER" -d postgres -v ON_ERROR_STOP=1 \
    -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '\''$POSTGRES_DB'\'' AND pid <> pg_backend_pid();" \
    -c "DROP DATABASE IF EXISTS \"$POSTGRES_DB\";" \
    -c "CREATE DATABASE \"$POSTGRES_DB\" OWNER \"$POSTGRES_USER\";"
'
if ! docker compose exec -T postgres sh -eu -c '
  psql -X -w -q -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
    -v ON_ERROR_STOP=1 -v VERBOSITY=terse --single-transaction -f -
' < "$RAW_FILE"; then
  echo "Restore replay failed. Database writers remain stopped." >&2
  exit 1
fi
docker compose exec -T postgres sh -eu -c '
  psql -X -w -q -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1 \
    -c "SELECT count(*) FROM public.projects;" \
    -c "DO \$check\$ BEGIN IF (SELECT count(*) FROM public.alembic_version) <> 1 THEN RAISE EXCEPTION '\''Expected one Alembic revision in restored catalog'\''; END IF; END \$check\$;"
' >/dev/null

# Role definitions are cluster-wide, but database grants need to be reapplied
# after replacing the database. Leave writers stopped if replay or checks fail.
if has_service "$services" app-role; then
  docker compose run -T --rm --no-deps app-role
fi
if has_service "$services" audit-role; then
  docker compose run -T --rm --no-deps audit-role
fi
if has_service "$services" activity-core-role; then
  docker compose run -T --rm --no-deps activity-core-role
fi

set --
for service in backend audit-maintenance activity-service; do
  if has_service "$running" "$service"; then
    set -- "$@" "$service"
  fi
done
if [ "$#" -gt 0 ] && ! docker compose start "$@"; then
  docker compose stop "$@" || true
  echo "Restore completed, but resuming the previously running writers failed." >&2
  exit 1
fi

echo "Restore completed. Verify login, projects, boards, products and executions."
