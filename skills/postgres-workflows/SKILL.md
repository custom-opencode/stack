---
name: postgres-workflows
description: Work with PostgreSQL — connect via psql to project containers or Postgres.app, schema inspection, SQL execution, backup/restore with pg_dump, and the postgres MCP server in the docker-mcp profile. Use when the user mentions SQL, база данных, postgres, psql, таблицы, миграции, dumps, or a project has a database service.
---

# PostgreSQL in the stack

Client: `psql` / `pg_dump` / `pg_restore` from brew `libpq` (psql 19.x; server
versions stay independent). Servers: per-project containers (`postgres:19` via docker-compose; the official image
18+ mounts the volume at `/var/lib/postgresql`). Human GUI (pgAdmin/DBeaver)
is the user's own, outside the stack.

## Connect (state first)

```
psql --version
docker compose ps postgres              # is the project DB up? which port?
psql "postgresql://postgres:postgres@127.0.0.1:<port>/<db>" -c '\conninfo'
```

Credentials live in each project's compose file / .env — read them there; never
invent passwords.

## Inspection cycle (read-only habit)

```
\l              -- databases
\dt+            -- tables with sizes
\d <table>      -- columns, indexes, constraints
\dn, \dv, \df   -- schemas, views, functions
select pg_size_pretty(pg_database_size(current_database()));
```

Run one-shot queries with `psql ... -c "..."`; multi-statement work via
`psql ... -f file.sql` or a heredoc. Wrap risky statements in a transaction
(`begin; ... rollback;` first, re-run with `commit;` when reviewed).

## MCP alternative

`tools.docker_mcp.*` — the `postgres` server (Postgres MCP Pro,
`--access-mode=restricted`: read-only SQL, schema introspection, health checks).
Configure its `DATABASE_URI` via `docker mcp profile config stack --set` when a
long-lived connection is useful; for per-project work psql is more direct.

## Backup / restore (the "conservation" pattern)

For **containerized** DBs, dump/restore with the server's own client inside the
container — versions always match (host libpq may be newer and emit harmless
`SET`-warnings against older servers):

```
docker compose exec postgres pg_dump -Fc -U postgres <db> > <backup>.dump
pg_restore --list <backup>.dump                                   # inspect contents
docker compose exec -T postgres pg_restore -d <db> -U postgres \
    --clean < <backup>.dump                                       # restore
```

Host-side fallback (psql/pg_dump from libpq): `pg_dump -Fc "URI" -f file.dump`,
`pg_restore -d "URI" file.dump` — ignore unknown-`SET` warnings when the client
is newer than the server; for `psql -c` flows they never appear.

Store dumps inside the project (e.g. `<project>/backups/`), never in `$HOME`.

## Rules

- Destructive SQL (`drop`, `truncate`, `update`/`delete` without `where`) — only
  after showing the user what it will affect.
- Server versions may differ from client 19 — pin server images per project
  (postgres:19 everywhere) and never "upgrade" a data volume silently.
