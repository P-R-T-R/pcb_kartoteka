#!/bin/sh
set -eu

: "${PGHOST:?Set PGHOST}"
: "${PGDATABASE:?Set PGDATABASE}"
: "${PGUSER:?Set PGUSER}"
: "${PGPASSWORD:?Set PGPASSWORD}"
: "${AUDIT_DB_PASSWORD:?Set a persistent hex audit password}"
case "$AUDIT_DB_PASSWORD" in *[!0-9a-fA-F]*) echo "AUDIT_DB_PASSWORD must be hex" >&2; exit 1;; esac
[ "${#AUDIT_DB_PASSWORD}" -ge 64 ] || { echo "Use at least 32 random bytes for the audit password" >&2; exit 1; }
case "${1:-}" in "") role_only=false;; --role-only) role_only=true;; *) exit 2;; esac

# Read psql commands from a file, leaving standard input for libpq's password
# prompts. psql encrypts the password on the client. Never pass it in SQL.
umask 077
script=$(mktemp)
trap 'rm -f "$script"' EXIT
cat >"$script" <<'SQL'
BEGIN;
SELECT pg_advisory_xact_lock(7066606, 3);
SELECT NOT EXISTS (SELECT FROM pg_roles WHERE rolname='pcb_audit_maintainer') AS create_role \gset
\if :create_role
CREATE ROLE pcb_audit_maintainer LOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
COMMENT ON ROLE pcb_audit_maintainer IS 'PCB Kartoteka audit maintenance';
SET LOCAL password_encryption = 'scram-sha-256';
\password pcb_audit_maintainer
\endif
DO $check$
BEGIN
    IF NOT EXISTS (
        SELECT FROM pg_roles r WHERE r.rolname='pcb_audit_maintainer' AND r.rolcanlogin
          AND NOT (r.rolsuper OR r.rolcreatedb OR r.rolcreaterole OR r.rolreplication
                   OR r.rolbypassrls OR r.rolinherit)
          AND shobj_description(r.oid, 'pg_authid') = 'PCB Kartoteka audit maintenance'
          AND NOT EXISTS (SELECT FROM pg_auth_members WHERE member=r.oid)
    ) THEN
        RAISE EXCEPTION 'The audit role name is occupied by an incompatible role';
    END IF;
END
$check$;
SELECT format('GRANT CONNECT ON DATABASE %I TO pcb_audit_maintainer', current_database()) \gexec
\if :role_only
\else
GRANT USAGE ON SCHEMA public TO pcb_audit_maintainer;
GRANT SELECT, DELETE ON public.integration_api_requests TO pcb_audit_maintainer;
\endif
COMMIT;
SQL
printf '%s\n%s\n' "$AUDIT_DB_PASSWORD" "$AUDIT_DB_PASSWORD" |
    psql -X -w -q -v ON_ERROR_STOP=1 -v role_only="$role_only" -f "$script" >/dev/null
# On a replay the existing role and credential are preserved. Wrong input
# fails this check instead of rotating the credential of a running worker.
PGUSER=pcb_audit_maintainer PGPASSWORD="$AUDIT_DB_PASSWORD" psql -X -w -qAtc 'SELECT 1' >/dev/null
