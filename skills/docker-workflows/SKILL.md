---
name: docker-workflows
description: Run and manage Docker containers/compose stacks in this stack — daemon state checks, docker-compose per project, Docker MCP gateway profile, image cleanup. Use when the user mentions docker, контейнеры, docker-compose, "подними базу", images, volumes, or a project needs a containerized service.
---

# Docker in the stack

Docker Desktop self-updates (if it predates the stack, the vendor remains its
owner; a fresh machine gets it via the stack's cask). CLI + `docker compose` +
the `docker-mcp` MCP server
(via `docker mcp gateway run --profile stack`, Code Mode: `tools.docker_mcp.*`).

## State first, always

```
docker info          # daemon up?
docker ps -a         # what is running/exited
docker compose ls    # compose stacks
docker system df     # disk usage (images/volumes) — clean before they pile up
```

If the daemon is down: `open -a Docker` and wait for `docker info` to succeed.
The `docker-mcp` MCP tools only work while the daemon runs.

## Per-project services (the standard pattern)

Every project owns its services in its own `docker-compose.yml` (see
union-financial-aid: postgres:19). Never create containers "somewhere":

```
cd <project> && docker compose up -d       # start
docker compose ps                          # state, ports
docker compose logs -f <service>           # follow logs
docker compose down                        # stop (keeps volumes)
docker compose down -v                     # stop + wipe volumes (destructive — confirm)
```

## Via MCP (docker-mcp)

`tools.docker_mcp.*` exposes the catalog's dynamic tools (`mcp-find`, `mcp-exec`)
and the `postgres` server (Postgres MCP Pro). Browser automation lives in the
dedicated `playwright` MCP — one browser stack per agent, no duplicates. For
project stacks plain `docker compose` CLI is more direct and stays visible in
the transcript.

## Housekeeping (run when disk usage grows)

```
docker system df            # what occupies space
docker image prune          # dangling images
docker container prune      # exited containers
docker volume ls            # volumes — NEVER prune volumes without listing them first (data!)
```

Volumes may hold database data — list, confirm with the user, then
`docker volume rm`. `docker system prune -a --volumes` is forbidden without an
explicit user request.

## Rules

- Project containers live in project compose files; no anonymous `docker run`s.
- Published ports: prefer `127.0.0.1:<port>` bindings.
- Update Docker Desktop itself (it self-updates); the stack only watches versions.
