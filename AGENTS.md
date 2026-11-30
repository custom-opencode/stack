# AGENTS.md — Stack agent instructions (fresh-clone bootstrap)

This file is the committed bootstrap: paths are not rendered yet. Your first action, before anything else:

1. Locate the directory containing this file — that is the stack root.
2. Run `bash <stack-root>/scripts/sync-agents.sh` — it renders this file from `AGENTS.template.md` with the real paths (the render is local; git hides it via skip-worktree) and syncs registered projects.

All agent instructions (installed stack, first start, tools, workflow, conventions) live in `AGENTS.template.md` — after the render they appear here verbatim.
