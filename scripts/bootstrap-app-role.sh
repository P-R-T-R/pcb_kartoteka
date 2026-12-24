#!/bin/sh
set -eu

: "${PGHOST:?Set PGHOST}"
: "${PGDATABASE:?Set PGDATABASE}"
: "${PGUSER:?Set PGUSER}"
: "${PGPASSWORD:?Set PGPASSWORD}"
: "${DATABASE_TARGET_CONFIRMATION:?Set DATABASE_TARGET_CONFIRMATION}"
: "${CORE_RUNTIME_PASSWORD:?Set a persistent hex core runtime password}"
[ "$DATABASE_TARGET_CONFIRMATION" = "$PGHOST:${PGPORT:-5432}/$PGDATABASE" ] || {
    echo "Core runtime role target does not match DATABASE_TARGET_CONFIRMATION" >&2
    exit 1
}
case "$CORE_RUNTIME_PASSWORD" in *[!0-9a-fA-F]*) echo "CORE_RUNTIME_PASSWORD must be hex" >&2; exit 1;; esac
[ "${#CORE_RUNTIME_PASSWORD}" -ge 64 ] || { echo "Use at least 32 random bytes for the core runtime password" >&2; exit 1; }
[ "$CORE_RUNTIME_PASSWORD" != "$PGPASSWORD" ] || { echo "Core runtime requires its own password" >&2; exit 1; }
case "${1:-}" in "") role_only=false;; --role-only) role_only=true;; *) exit 2;; esac

# Give psql's password prompt stdin. The cleartext password never appears in SQL.
umask 077
script=$(mktemp)
trap 'rm -f "$script"' EXIT
cat >"$script" <<'SQL'
BEGIN;
SELECT pg_advisory_xact_lock(7066606, 6);
DO $check$
BEGIN
    IF EXISTS (
        SELECT FROM pg_database d, LATERAL aclexplode(coalesce(d.datacl, acldefault('d', d.datdba))) acl
        WHERE d.datname=current_database() AND acl.grantee=0 AND acl.privilege_type='CREATE'
    ) OR EXISTS (
        SELECT FROM pg_namespace n, LATERAL aclexplode(coalesce(n.nspacl, acldefault('n', n.nspowner))) acl
        WHERE n.nspname='public' AND acl.grantee=0 AND acl.privilege_type='CREATE'
    ) THEN
        RAISE EXCEPTION 'PUBLIC has permanent CREATE rights in the catalog; review existing privileges before installing the core runtime role';
    END IF;
END
$check$;
SELECT NOT :grant_phase AND NOT EXISTS (SELECT FROM pg_roles WHERE rolname='pcb_app_runtime') AS create_role \gset
\if :create_role
CREATE ROLE pcb_app_runtime LOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
SELECT format('COMMENT ON ROLE pcb_app_runtime IS %L', 'PCB Kartoteka customer core runtime: ' || current_database()) \gexec
SET LOCAL password_encryption = 'scram-sha-256';
\password pcb_app_runtime
SELECT format('GRANT CONNECT ON DATABASE %I TO pcb_app_runtime', current_database()) \gexec
\endif
DO $check$
BEGIN
    IF NOT EXISTS (
        SELECT FROM pg_roles r WHERE r.rolname='pcb_app_runtime' AND r.rolcanlogin
          AND NOT (r.rolsuper OR r.rolcreatedb OR r.rolcreaterole OR r.rolreplication
                   OR r.rolbypassrls OR r.rolinherit)
          AND shobj_description(r.oid, 'pg_authid') = 'PCB Kartoteka customer core runtime: ' || current_database()
          AND NOT EXISTS (SELECT FROM pg_auth_members WHERE member=r.oid OR roleid=r.oid)
          AND NOT EXISTS (SELECT FROM pg_shdepend
                          WHERE refclassid='pg_authid'::regclass AND refobjid=r.oid AND deptype='o')
    ) THEN
        RAISE EXCEPTION 'Core runtime role name is occupied by an incompatible role';
    END IF;
END
$check$;
\if :grant_phase
SELECT format('REVOKE ALL ON DATABASE %I FROM pcb_app_runtime', current_database()) \gexec
SELECT format('GRANT CONNECT ON DATABASE %I TO pcb_app_runtime', current_database()) \gexec
\if :role_only
\else
DO $check$
BEGIN
    IF (SELECT count(*) FROM public.alembic_version) <> 1
        OR NOT EXISTS (SELECT FROM public.alembic_version WHERE version_num IN ('046_integration_audit_retention','047_integration_write')) THEN
        RAISE EXCEPTION 'Core runtime grants require catalog revision 046 or 047';
    END IF;
END
$check$;
REVOKE ALL ON SCHEMA public FROM pcb_app_runtime;
GRANT USAGE ON SCHEMA public TO pcb_app_runtime;
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM pcb_app_runtime;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM pcb_app_runtime;
GRANT SELECT, INSERT, UPDATE, DELETE ON
    public.projects, public.boards, public.board_executions,
    public.products, public.product_boards, public.assembly_boards,
    public.assembly_composition_items, public.eskd_entries, public.eskd_product_executions,
    public.eskd_designations, public.eskd_counters, public.eskd_migration_state,
    public.eskd_migration_board_decisions, public.service_branding, public.users
    TO pcb_app_runtime;
GRANT SELECT, INSERT, UPDATE ON public.integration_api_keys TO pcb_app_runtime;
SELECT EXISTS (SELECT FROM public.alembic_version WHERE version_num='047_integration_write') AS write_contract \gset
\if :write_contract
GRANT SELECT, INSERT ON public.integration_command_receipts TO pcb_app_runtime;
\endif
GRANT SELECT, INSERT ON public.audit_logs, public.integration_api_requests TO pcb_app_runtime;
GRANT INSERT ON public.activity_outbox_events TO pcb_app_runtime;
-- The ORM returns generated columns after an insert into the outbox.
GRANT SELECT (occurred_at) ON public.activity_outbox_events TO pcb_app_runtime;
DO $check$
BEGIN
    IF has_database_privilege('pcb_app_runtime', current_database(), 'CREATE')
       OR has_schema_privilege('pcb_app_runtime', 'public', 'CREATE')
       OR has_table_privilege('pcb_app_runtime', 'public.alembic_version', 'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
       OR has_table_privilege('pcb_app_runtime', 'public.integration_api_requests', 'UPDATE,DELETE,TRUNCATE')
       OR has_table_privilege('pcb_app_runtime', 'public.audit_logs', 'UPDATE,DELETE,TRUNCATE')
       OR has_table_privilege('pcb_app_runtime', 'public.activity_outbox_events', 'UPDATE,DELETE,TRUNCATE') THEN
        RAISE EXCEPTION 'Core runtime has unexpected inherited catalog privileges';
    END IF;
END
$check$;
\endif
\endif
COMMIT;
SQL
printf '%s\n%s\n' "$CORE_RUNTIME_PASSWORD" "$CORE_RUNTIME_PASSWORD" |
    psql -X -w -q -v ON_ERROR_STOP=1 -v grant_phase=false -v role_only="$role_only" -f "$script" >/dev/null
# Refuse a stale secret for an existing role before changing its ACL.
PGUSER=pcb_app_runtime PGPASSWORD="$CORE_RUNTIME_PASSWORD" psql -X -w -qAtc 'SELECT 1' >/dev/null
psql -X -w -q -v ON_ERROR_STOP=1 -v grant_phase=true -v role_only="$role_only" -f "$script" >/dev/null
