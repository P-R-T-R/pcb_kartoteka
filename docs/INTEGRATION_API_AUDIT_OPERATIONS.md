# Integration API audit operations

Each integration request admitted by the per-key endpoint limiter commits one record in `public.integration_api_requests` before opening the read-only catalog snapshot. Invalid credentials and requests rejected by the limiter do not create request-audit records. Records contain the key identifier, timestamp, method, path and source address. The Bearer credential and query parameters are excluded. Audit writes and last-use updates share a transaction. A PostgreSQL resource error, lock timeout or statement timeout during the audit write returns HTTP 503 with `Retry-After` and closes catalog access for that request. A persistent 503 requires investigation of the database or its storage.

## Customer configuration

Run the `audit-maintenance` Compose service with the same direct PostgreSQL target as the backend. `DATABASE_URL` is a database secret and `DATABASE_TARGET_CONFIRMATION` identifies its host, port and database. The service needs `SELECT` and `DELETE` on `public.integration_api_requests`. PostgreSQL handles reclamation and the maintenance process requires no table ownership. Configure the retention setting identically for the backend and worker.

The customer Compose job `audit-role` creates the dedicated login `pcb_audit_maintainer` after database migration and backend readiness. Generate `AUDIT_DB_PASSWORD` as at least 32 random bytes in hex and keep it in the protected deployment secret store. The maintenance service receives this login and its database target. The provisioning job alone uses the PostgreSQL bootstrap credentials for this step. On restart it checks the existing login. Changing the password in the deployment file alone does not rotate the database password.

| Setting | Default | Purpose |
|---|---:|---|
| `INTEGRATION_AUDIT_MAINTENANCE_ENABLED` | `true` in customer backend Compose | Moves retention deletion off the API request path when the worker is present. |
| `INTEGRATION_AUDIT_RETENTION_DAYS` | `90` | Days of request history. The worker accepts 90 to 3,650 days. |
| `INTEGRATION_AUDIT_MAINTENANCE_INTERVAL_SECONDS` | `300` | Time between completed worker cycles. Accepts 10 to 3,600 seconds. |
| `INTEGRATION_AUDIT_STORAGE_WARNING_BYTES` | `536870912` | Warning threshold for the audit relation and its indexes, including storage overhead. |

Keep the legacy `INTEGRATION_AUDIT_MAX_*` settings unset for customer installations. The initial sizing scenario is 10,000 authenticated requests per day, or roughly 900,000 retained records over 90 days. Increase disk headroom and the relation warning threshold for higher sustained traffic or longer retention. Request latency depends on the selected endpoint and the size of its catalog. Use the capacity measurements for the audit path separately from estimates for export and large catalog queries.

Use the migration role to apply Alembic revision `046_integration_audit_retention` through the normal upgrade procedure after verifying the backup. The revision adds a retention index and two table-specific autovacuum thresholds. Index creation takes a table lock that conflicts with audit inserts while PostgreSQL builds the index. Allow a maintenance window when upgrading a populated audit table. The revision preserves existing rows, permissions and the server timestamp default. Schema rollback removes the retention index and managed table settings. A rollback of the schema has no effect on rows already removed by the retention policy.

## Capacity qualification

An isolated PostgreSQL 16.16 test ended with 920,000 retained records using 264.2 MiB of total relation storage. The heap occupied 175.3 MiB and the indexes occupied 88.8 MiB. The fixture used representative longest catalog paths and IPv6 addresses. Budget approximately 0.3 KiB per retained request as an initial estimate. Reserve at least 1 GiB for this audit relation at 10,000 requests per day and 90 days of retention, in addition to the capacity for WAL, backups and other tables. Confirm the estimate against observed use after deployment.

On the populated fixture, 2,000 authenticated catalog GET requests completed at 46 requests/second with up to 20 in flight. A second run completed 8,000 GET requests at 59 requests/second with up to 32 in flight. All 10,000 requests returned HTTP 200 and created exactly 10,000 audit rows. Cleanup ran alongside the requests. PostgreSQL reclaimed pages after expiry, and two cycles each inserted 10,000 replacement rows into the existing heap allocation. The audit indexes grew by approximately 2.4 MiB across the complete run. The lab used accelerated autovacuum scheduling to observe reclamation, with the deployment's table thresholds unchanged. Two replacement cycles establish short-term reuse of heap pages. The index growth means that long-term physical storage stability is still unverified. Monitor the table and each index separately across repeated replacement cycles before extrapolating capacity.

The load generator exercised the projects route directly through ASGI using 128 test credentials with all-project scope. For clients sharing a gateway IP address, the customer gateway also applies its configured 20 API requests per second and burst of 40. Capacity planning should include this ingress limit as well as each key's endpoint rate limit.

## Routine operation

The worker processes expired audit rows for active and revoked keys in ascending timestamp order. It commits batches of up to 1,000 deletions and stops after 10 batches per cycle. A busy peer or transient database failure is retried. The timestamp boundary is computed on PostgreSQL as elapsed 24-hour days. Existing user, key and catalog tables are outside the cleanup.

Keep `autovacuum` and `track_counts` enabled in PostgreSQL 16. The migration sets the audit table's vacuum trigger to approximately 500 dead rows plus 1% of its estimated live rows. Ordinary autovacuum makes heap and index space available for reuse. The table keeps its allocated file space at its working size because `vacuum_truncate=false` avoids taking an exclusive lock to return empty tail pages to the filesystem. Budget disk space for that working size, PostgreSQL WAL, other tables, backups and free capacity for recovery. [PostgreSQL 16 routine vacuuming](https://www.postgresql.org/docs/16/routine-vacuuming.html)

The worker emits a JSON record on each cycle. Monitor `allocated_bytes`, `heap_bytes`, `index_bytes`, `retained_rows`, `expired_rows`, `estimated_dead_rows`, `autovacuum_dead_row_threshold` and `last_autovacuum_at`. The service reports a warning when storage reaches its configured threshold, expired rows are left after a cycle, autovacuum is ineffective, or the estimated dead-row count exceeds twice its current autovacuum threshold. A new or lightly used database can have a null `last_autovacuum_at` until the threshold is reached. A growing expired backlog or dead-row count with an unchanged vacuum timestamp warrants checking long transactions, vacuum activity and the size of the allocated volume. Monitor actual free space on the PostgreSQL data and WAL filesystems through the host or hosting provider. That signal also covers data outside the audit relation.

The service health check uses recent successful maintenance cycles. Check the container health and cycle logs after startup, a database restart or a warning.

```bash
docker compose ps audit-maintenance
docker compose logs --tail 20 audit-maintenance
docker compose exec -T audit-maintenance \
  python -c 'from pcb_native_cli import main; main()' audit --once
```

The last command runs one bounded cycle immediately. It exits unsuccessfully if the scheduled worker holds the cycle lock, the database is unavailable, or autovacuum is disabled. A successful cycle that reports `warning` still merits the corresponding storage or backlog check. For a full volume, restore free space or expand the volume, verify PostgreSQL health, and confirm a scoped authenticated request can commit its audit row. Retain the configured history throughout recovery.

## Measured planning workload

A disposable PostgreSQL 16.16 installation retained 900,000 request records with a 90-day policy. Thirty accelerated cycles removed 10,000 expired records each. Each cycle ended with 900,000 live rows and zero expired rows. All 360 concurrently admitted HTTP requests had a matching audit entry. The final relation occupied 273.72 MiB, including 179.12 MiB of heap and 94.53 MiB of indexes. The final ten cycles ranged over 0.049% of the relation size. PostgreSQL used the release table settings with a one-second autovacuum polling interval in the experiment.

For this traffic mix, reserve at least 1 GiB for the audit relation, separate from PostgreSQL WAL, backups, other tables and free space for recovery. Keep the 512 MiB warning enabled. Monitor weekly heap and per-index sizes at comparable retained counts. Longer request paths, a longer retention window, delayed vacuum or a different traffic mix can change the working size. If the warning persists, first check expired backlog, long transactions and autovacuum progress. Arrange additional disk capacity and rehearse any index maintenance on a restored copy before a maintenance window. The measurement covered thirty turnover cycles.
