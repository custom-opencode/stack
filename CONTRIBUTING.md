# Contributing

Propose anything: bugs, ideas, customization, questions. An issue with the
problem described in plain words is enough — you don't need to write bash.

## How to propose

- **Issue** — what doesn't work, or what you'd like. That alone is enough.
- **PR** — if you're comfortable with git: fork → branch `fix/…` → changes → push → Pull Request.
- **Anything else** — a sketch, a snippet, a screenshot, half an idea: open an issue.

## Contributor workflow

`workflow.txt` is a local-only, gitignored file (the author's personal git
flow) — ignore it. Any flow that ends in a PR works:

```
fork → branch (fix/… or feature/…) → commit → push → Pull Request
```

One commit per logical change is preferred.

## The few rules (what every change is checked against)

1. **Idempotency** — running any script twice is safe
2. **No secrets in the repo** — templates only; personal values live in `~/.stack-secrets.sh` / `.zshrc`
3. **Path-agnostic** — every script locates its own root (`STACK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"`); no hardcoded `$HOME/stack` in code. Project configs (`gen-opencode-config.sh`) bake absolute paths at generation time; `sync-agents.sh` rewrites them if the stack moves
4. **AGENTS.md is generated** — the committed source is `AGENTS.template.md` (with a `{{STACK}}` placeholder); `AGENTS.md` is a committed thin bootstrap for fresh clones, replaced by a local render on the first setup run (git hides the render via `skip-worktree`). Edit the template, never the render
5. **Consistent docs** — counters (CLI/MCP/skills/steps) and commands match across README, `AGENTS.template.md`, STACK.md. Don't verify by hand: `bash scripts/check-docs.sh` does it (also wired into `check-all.sh`)
6. **Project-scoped** — no changes that make the stack global
7. **Manifest-driven** — component lists live in `stack.json`; setup, update, teardown, watch and the generated OpenCode config all read from it. Add a component in the manifest and the relevant script together

Verify your change before pushing: `bash -n` every touched `.sh`, then
`bash scripts/check-all.sh` and `bash scripts/check-docs.sh` — both must be
green. There is no CI; these checks run when someone runs them.

## Building another stack (design, data science, …)

A stack = a declaration of components (`stack.json`) + the same lifecycle
scripts. To derive a new stack:

1. Fork/copy this repo (or start from `stack.template/`); edit `stack.json` — MCP servers (the OpenCode config is generated from this list), brew formulae/casks, npm CLIs, craft apps, skills groups.
2. Edit `AGENTS.template.md` (agent-facing instructions: first start, tools) and `STACK.md` (user manual) for your component set; keep the counters consistent — `bash scripts/check-docs.sh` enforces them.
3. The lifecycle scripts read the manifest, but new component-specific install steps must be wired into `setup.sh`, and their artifacts registered in `teardown.sh` so uninstall stays complete.
4. The user experience stays the same: clone → `opencode` → "Set up the stack" — the agent leads.

## Code of Conduct

Not set up — for a personal repository it isn't required. If the project grows, GitHub enables the standard one in a single click.
