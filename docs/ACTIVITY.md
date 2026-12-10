# Activity service

The standard Compose distribution starts activity-service and its migration job from the dedicated Activity image. Both databases and the role provisioning jobs use the pinned PostgreSQL image. The service and its database have no published ports. Activity uses its own database owner, core outbox reader and runtime writer. Generate and retain independent credentials for all three.

## Installation and upgrade

1. Back up the core and Activity databases before upgrading.
2. Compare `docker compose config --images` with [the pinned release references](../release-manifest.json), then run `docker compose pull`.
3. Stop `activity-service` before an upgrade of an existing installation.
4. Run `docker compose up -d --wait --wait-timeout 180`.
5. Verify `docker compose ps -a`: migration and role-bootstrap jobs must exit 0;
   both databases and both application services must be healthy.
6. Check `docker compose exec -T activity-service python -c "import urllib.request; print(urllib.request.urlopen('http://127.0.0.1:8000/health').read().decode())"`.
   Backlog should drain after normal edits. Investigate persistent backlog or
   unhealthy responses; database availability alone does not prove delivery.

The worker has no host port. Core access is limited to the outbox and its
delivery fields. The Activity database runtime role can select and append
events, not update/delete them or change schema. A one-shot owner migration
prepares the schema before the limited worker starts. Existing pilot events are
preserved by the migration chain.

## Backup and recovery

Use `sh scripts/backup.sh` for core data and `sh scripts/backup-activity.sh` for
the Activity database. Copy both outside the database host with encryption and
retention. Keep dumps until automated physical recovery is proven. The Activity
backup is separate: a backup of the core PostgreSQL volume does not include it.

For a consistent recovery point, pause user writes and stop `activity-service`
before taking both backups. Resume it afterward. On restore, stop the worker,
restore both snapshots into an isolated installation first, run migrations and
role jobs, then verify history and delivery. A core snapshot with events marked
delivered must not be paired silently with an older Activity snapshot. Missing
events require a reviewed replay of core outbox events; do not delete history
or reset all delivery flags as a routine restore operation.

For application rollback, stop the worker and retain its database and the core
outbox. Use the previously approved application digests. Do not downgrade the
Activity schema or delete its volume automatically. Queued events remain for
the next compatible worker. The existing administrator journal uses core audit
records and remains available while the mirror worker is stopped.

A failed Activity restore may leave the target database empty or partially populated. Keep traffic paused, restore a verified matching pair into an isolated environment, compare historical event counts and pending deliveries, and verify a new event before switching traffic.
