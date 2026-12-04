# AGENTS.md — Stack agent instructions

<!-- STACK:START -->
## Installed stack

The stack lives in `{{STACK}}`. Start OpenCode there (or in any project attached to it). All scripts are in `{{STACK}}/scripts/`.

## ⭐ FIRST START — agent-driven (do this when `~/.stack-secrets.sh` is missing)

If `~/.stack-secrets.sh` does not exist, the stack is not configured yet. **You lead the setup.** The user only does what only a human can do: type answers, confirm in the browser, enter passwords in prompts. Everything else you run and verify yourself.

### Golden rules

- Don't ask before installing — setup.sh handles installation; you handle configuration.
- Every optional feature (proxy, git identity, Wolfram, Firecrawl, sudo) is a question with a consequence: if the user declines, tell them plainly what will not work. Declined = skipped, never half-configured.
- Never run `scripts/teardown.sh` while debugging — it is for full removal only. Never pipe canned answers into it.
- An existing filled `first-start.txt` or an existing `~/.stack-secrets.sh` means personal data is already known: do NOT delete or overwrite it. `scripts/apply-first-start.sh` is idempotent and safe to re-run; an EMPTY form is not.

### Procedure

0. **Form first, install second** — this order matters: the setup downloads
   through the proxy, so the personal data must be in place before
   `setup.sh` runs. Read the template `{{STACK}}/first-start.template.txt`
   to know the fields.
1. Ask the user in chat, one block of questions at a time:
   - Proxy line in whatever format the user has (`host:port:login:password`, a URL like `http://login:pass@host:port`, or any string that contains the parts — split it into PROXY_HOST/PROXY_USER/PROXY_PASS yourself) + subscription expiry (optional, ask for it if the user knows it) — if declined: web access and git-via-proxy will not be routed through the proxy (direct connection is used; may fail where GitHub is blocked)
   - git name/email — if declined: commits and PRs from the agent will not be possible
   - Wolfram ID + password (optional) — if declined: license activation is interactive, the user signs in inside `wolframscript`
   - Firecrawl (optional) — if declined: web-scraping skills will not authenticate
2. Create `{{STACK}}/first-start.txt` from the template, write in the values the user gave (leave declined fields empty).
3. Run `bash {{STACK}}/scripts/apply-first-start.sh` — it validates and writes `~/.stack-secrets.sh`.
4. Verify: `bash {{STACK}}/scripts/proxy.sh test` — must report a live proxy and a working GitHub API.
5. **Install**: if `scripts/setup.sh` has not run yet (quick check: no `craft-cli/` or no `.opencode/opencode.json` in the stack folder), run `bash {{STACK}}/scripts/setup.sh` — it installs everything (13 steps; brew steps take minutes; macOS may ask for the password in the terminal). If the proxy was configured, export its env for the run: `source {{STACK}}/scripts/proxy.sh; export http_proxy HTTP_PROXY https_proxy HTTPS_PROXY all_proxy no_proxy` (a fresh terminal or a restart of OpenCode picks this up automatically from `.zshrc`).
6. **After setup — restart**: tell the user to restart OpenCode (and, if a long-lived terminal was used, to open a new one) so the generated config (MCP + skills) and the proxy env load. The agent may keep working in the current session and re-check MCP availability later.
7. Craft Apps GUI: hdiutil is blocked inside the OpenCode sandbox — print the command `bash {{STACK}}/scripts/craft-install.sh` for the USER to run in their own terminal (it asks for the password there); you only verify the result afterwards.
8. tldraw Desktop (GUI canvas, https://office.tldraw.com): installed automatically by the brew cask `tldraw` (setup step 1; auto-updates) — check `ls -d /Applications/tldraw*.app` (the app is named «tldraw office.app», NOT tldraw.app). If it is truly missing: `brew install --cask tldraw`. The `tldraw` MCP and the `tldraw-offline` skill work with it; the skill appears after the first app launch, then `consolidate-skills.sh`.
9. Wolfram license: check `bash {{STACK}}/scripts/check-wolfram-license.sh`; if expired, try `wolframscript -activate` non-interactively with the WOLFRAM_ID/PASS from the form; if those are absent — the user signs in interactively in `wolframscript`.
10. Firecrawl (optional): ask the user for the API key (firecrawl.dev → dashboard) and run it yourself: `firecrawl login -k <key>`; if the user prefers not to paste the key, run `firecrawl login --browser` — the command runs in your terminal, the user only confirms in the browser. Verify with `firecrawl --status`.
11. Projects: ask which folders should use the stack, then `bash {{STACK}}/scripts/new-project.sh <path>` for each (any folder, git not required).
12. Finish: `bash {{STACK}}/scripts/check-all.sh` — every row must be ✅ — and remind the user to restart OpenCode in each project folder (the config was generated mid-session).

## Repository map ({{STACK}})

| File / folder | Purpose |
|:---:|:---:|
| `AGENTS.template.md` | Agent instructions source (a path placeholder is substituted on render); `AGENTS.md` is a committed bootstrap for fresh clones, overwritten by a local render — edit the template only |
| `stack.json` | Declarative manifest: MCP servers (the config is generated from it), brew/npm lists, craft apps, skills counts — the place to add or remove a component |
| `README.md` | Human documentation |
| `STACK.md` | Full tool reference (keybinds, examples) |
| `scripts/` | All stack scripts (setup, update, check, teardown, projects, proxy, …) |
| `.brew-pre-manifest.txt` | Pre-install snapshot of brew packages — teardown `--deep` uses it to know what the user had before; never delete it. Corrected 2026-12-04 by the Director's decision: mactex was stack-installed (a past teardown cycle misaccounted it). `--deep` also uninstalls ALL stack casks (incl. conditional ones — docker-desktop, visual-studio-code) and offers removal of stack apps left in /Applications un-managed by brew (manual leftovers of broken teardowns) |
| `first-start.template.txt` | First-start form template |
| `projects.txt` | Project registry (personal, gitignored) |
| `aris-skills.txt` | 14 ARIS skills |
| `agents/` | AI department source agents (lead/implementer/reviewer/tester/researcher) — rendered to projects by gen-opencode-config.sh; manifest: `stack.json → agents` |
| `commands/` | Department ritual slash-commands (`/team/delegate|review|verify|audit|ship`) — rendered to projects' `.opencode/commands/team/` |
| `skills/` | 12 standalone skills (source, incl. ai-team orchestration) |
| `skills-store/` | Runtime store of 64 skills (gitignored, generated) |
| `craft-cli/`, `craft-downloads/` | Craft headless CLIs + DMG cache (gitignored) |
| `paraview-mcp/ · manim-mcp/ · julia-mcp/ · tldraw-mcp/ · aris-research-repo/ · WolframLanguageForJupyter/` | Cloned external repos (gitignored) |

## Scripts (in `scripts/`)

| Script | Purpose |
|:---:|:---:|
| `setup.sh` | Clean-macOS install (13 steps, idempotent) |
| `update-all.sh` | Full update (16 steps) + expiry tracking |
| `check-all.sh` | Health check (✅/❌ per component, incl. MCP modules) |
| `check-docs.sh` | Doc-consistency check (counters, cross-references, assets) — run instead of hand-verifying docs |
| `ecosystem-watch.sh` | Freshness/expiry report vs official upstreams (OpenCode tap, brew, Craft releases, npm, pypi, julialang, Wolfram license, proxy) — read-only |
| `gh.sh` | gh CLI wrapper: proxy env + retries (use for PRs, releases; merge may still need the GitHub API via curl) |
| `teardown.sh` | Uninstall everything the stack installed; keeps OpenCode itself |
| `new-project.sh` | Attach the stack to any folder (AGENTS.md + `.opencode/opencode.json`) |
| `detach-project.sh` | Detach (works even if the folder is already gone) |
| `worktree-overlay.sh` | Create a git worktree AND overlay the stack layer into it in one command (idempotent) |
| `global-bootstrap.sh` | Install/remove the global `/stack-connect` command (connect any folder from any session; `--remove` uninstalls) |
| `export-personal.sh` | Collect personal files (registry, form, secrets) for backup/migration |
| `import-personal.sh` | Restore personal files from an export backup on a new machine (+ expiry/registry diagnostics) |
| `sync-agents.sh` | AGENTS.md + configs → all projects (`--prune` drops dead registry entries; rewrites paths if the stack moved) |
| `gen-opencode-config.sh` | Generates `.opencode/opencode.json` (16 MCP + skills) with absolute paths |
| `sync-aris.sh` | ARIS skills → skills-store (list: aris-skills.txt) |
| `consolidate-skills.sh` | Assemble skills-store + clean global skill dirs |
| `craft-install.sh` | Install/update Craft Apps GUI |
| `proxy.sh` | Proxy routing (status / test / expiry / git on-off) |
| `chrome-version.sh` | Chrome version pinned by tldraw-cli |
| `check-wolfram-license.sh` | Wolfram license expiry |
| `apply-first-start.sh` | Validate the form → write `~/.stack-secrets.sh` |

## Tools

### Wolfram Language
- Free developer license; CLI: `wolframscript`; MCP server: `Wolfram`; Jupyter kernel: `wolframlanguage15`
- License renews every ~40 days at https://www.wolfram.com/engine/; license data lives in `~/Library/Wolfram*` and SURVIVES session resets and git pulls
- Activation creds: `~/.stack-wolfram.conf` (written by scripts/apply-first-start.sh); if absent — ask the user
- Expired: renew on the site → try `wolframscript -activate` (interactive unless WOLFRAM_ID/PASS exist in the form)
- Check: `wolframscript -code 'Print[$LicenseExpirationDate]'`
- Custom packages: none shipped; Jupyter integration: `{{STACK}}/WolframLanguageForJupyter/`

### Manim
- **Manim** (community) — the primary renderer, headless; **ManimGL** (3Blue1Brown) — separate interactive GUI CLI, no MCP
- Env: `{{STACK}}/manim-env` (Python 3.12); activate: `source {{STACK}}/manim-env/bin/activate`
- Run: `manim script.py SceneName` (GL: `manimgl script.py SceneName`); MCP server: `manim` (headless)

### ParaView
- Auto-detected: highest version wins via `stack_highest_version_app` (`scripts/lib/common.sh`; python primary, sort -V fallback, `head -1` only last resort); pvpython: `$PVAPP/Contents/bin/pvpython`; API: `paraview.simple`
- MCP server: `ParaView`; env: `{{STACK}}/paraview-mcp-env`
- **The MCP config launches `bash {{STACK}}/scripts/paraview-run.sh`** — the wrapper sets PYTHONPATH/DYLD_LIBRARY_PATH (incompatibilities between the app python and a venv) and auto-starts a headless pvserver on :11111 if none is running. So the MCP works out of the box, no GUI needed.
- Screenshots with the GUI visible: open the GUI, File → Connect → localhost:11111, press P — then read `{{STACK}}/paraview-mcp/screenshots/`
- **Shutdown:** close the GUI; `kill $(pgrep -f pvserver)`

### LaTeX
- MacTeX: `pdflatex document.tex`; VS Code: LaTeX Workshop

### Julia
- Via juliaup; CLI: `julia`; MCP server: `julia`
- Packages: 20 preinstalled (full list in STACK.md §4); add more: `julia -e 'using Pkg; Pkg.add("PackageName")'`

### tldraw
- MCP server: `tldraw` (30+ tools; server: `{{STACK}}/tldraw-mcp/`, Node.js, zero browser deps)
- Tools: create_geo, create_text, create_arrow, create_note, create_frame, move_shapes, group_shapes, set_camera, save_document, load_document, …
- Export `.tldr` → PNG/SVG via `@kitschpatrol/tldraw-cli`; after CLI updates re-check MCP file schema compatibility
- The MCP reliably creates/saves/edits `.tldr`; live sync with an already-open desktop canvas is not guaranteed

### BPMN (process models)
- BPMN Kit: one npm package = CLI `bpmnkit` (alias `casen`) + MCP server `bpmnkit` (Code Mode) + offline docs (`bpmnkit agent-card bpmn|dmn|form` — a ~1k-token self-sufficient cheat sheet)
- Workflow: write a compact spec (`*.txt`) → `bpmnkit build <spec>` (writes laid-out `.bpmn` + forms, lints) → `bpmnkit check …` → `bpmnkit view` / render. Never hand-edit `.bpmn` XML or DI coordinates
- `bpmnkit agent-card bpmn|dmn|form` — a ~1k-token self-sufficient cheat sheet; load once per session
- Skill: `bpmn-process` (in skills-store) holds the stack conventions (diagram paths are per project, set by the user)
- VS Code extension `bpmnkit.bpmnkit` (vsix from GitHub Releases, pinned in `stack.json` → `vsix_extensions`): preview beside source, lint, visual diff, local simulation
- Deploy to Camunda 8 only on explicit user request (`bpmnkit profile create …` + `--deploy`); everything else is local

### System tools (Docker, PostgreSQL, Playwright)
- **Docker**: CLI + `docker compose` + `docker-mcp` MCP server (`docker mcp gateway run --profile stack`; needs the daemon up — `docker info` first, `open -a Docker` if not). Installed and updated by the stack via the brew cask `docker-desktop` (the user disables Docker's own auto-update so brew stays the single version owner)
- Docker MCP profile `stack` (postgres server), created by setup.sh step 12; entry spec: `docker-mcp/postgres.yaml`
- **PostgreSQL**: client `psql`/`pg_dump`/`pg_restore` 19 from brew libpq (PATH exposed via a managed .zshenv line); servers run **per project** via docker-compose with `postgres:19`. Official image 18+ mounts the volume at `/var/lib/postgresql` (not `.../data` — the entrypoint refuses otherwise). Human GUI (pgAdmin/DBeaver) is the user's own, outside the stack
- **Playwright**: `@playwright/mcp` npm (Code Mode: `tools.playwright.*` — browser_*), chromium in ~/Library/Caches/ms-playwright; VS Code ext `ms-playwright.playwright` for the human
- Skills: `docker-workflows`, `postgres-workflows` — state-first cycles, housekeeping, backup/restore rules

### Craft Apps (office documents, ArtCraft)
- WordCraft / GridCraft / DeckCraft / PdfCraft / FigCraft — Word/Excel/PowerPoint/PDF/UI design, in /Applications
- MCP servers: `wordcraft`, `gridcraft`, `deckcraft`, `pdfcraft`, `figcraft`; headless CLI: `{{STACK}}/craft-cli/<name>-cli` (convert, run, inspect, info, commands)
- **Final office deliverables (.docx/.xlsx/.pptx/.pdf) go through Craft Apps**, not python scripts
- `.tex` compilation is still pdflatex; WordCraft only imports/exports .tex
- Live mode (edits in an open window): `/Applications/<App>.app/Contents/MacOS/<app> --control 798X`; ports: wordcraft 7981, gridcraft 7982, deckcraft 7983, pdfcraft 7984, figcraft 7985
- GUI install/update: `bash {{STACK}}/scripts/craft-install.sh`; the skill `craft-office` holds the detailed workflow

### Jupyter
- Env: `{{STACK}}/jupyter-env`; run: `source {{STACK}}/jupyter-env/bin/activate && jupyter-lab`
- Kernels: Python 3.12 + Wolfram Language 15; packages: numpy, matplotlib, pandas, sympy, plotly, ipywidgets, openpyxl, markitdown

### VS Code
- Extensions: 10 stack extensions per `stack.json → vscode_extensions` (incl. Jupyter, Python, Julia, LaTeX, Wolfram, Docker, Playwright); config: `~/Library/Application Support/Code/User/settings.json`

## OpenCode specifics
- Project-scoped: MCP config lives in the project's `.opencode/opencode.json` (generated by scripts/gen-opencode-config.sh); outside attached projects the agent sees none of the stack — this is deliberate: nothing global leaks into other sessions
- **Version:** OpenCode **v2** (brew `anomalyco/tap/opencode-v2`, v1 removed). v2 casualties: no LSP servers (the `lsp` field is ignored), no `OPENCODE_DISABLE_*_SKILLS` variables; v1-form MCP configs are normalized automatically
- **Known MCP fixes (built into setup.sh / update-all.sh — do not "clean up"):**
  - `mcp[cli]<2` pinned in julia-mcp-env, manim-env, paraview-mcp-env — mcp 2.x (2025-11) renamed FastMCP and breaks the servers
  - ParaView server: run via venv python with `PYTHONPATH` (ParaView app's `Contents/Python` + `Libraries/lib/python3.12` + venv site-packages) and `DYLD_LIBRARY_PATH` (`Contents/Libraries` + `Contents/Frameworks`) — pvpython's bundled python has no `_ssl`; the server code is patched (`instructions=` instead of `system_prompt=`) and needs the fresh `typing_extensions.py` copied next to it
  - manim server needs `PATH` with `manim-env/bin` (set in the generated config)
  - ParaView MCP only fully works with `pvserver --multi-clients --server-port=11111` running (see the workflow above) — without it the server starts but tools fail to connect; that is expected, not a bug
- **Code diagnostics:** run linters/compilers/tests directly — `bash -n` (.sh), `python` (.py), `npm run build` (.ts), `julia` (.jl), `pdflatex` (.tex). Verify edits with a compiler before claiming success
- Skills: 64 in `{{STACK}}/skills-store` (Firecrawl 37, ARIS 14, standalone 12, tldraw-offline 1 — the last one appears after the first tldraw Desktop launch, then `consolidate-skills.sh`)
- ARIS runs local-only: external Codex/Oracle/manual-review MCPs are NOT available
- Multi-round verification uses local OpenCode subagents; never call it independent cross-model review
- For research claims, explicitly separate verified / inferred / unknown; a missing source is not confirmation

### Visualization routing
- `render-visual` — polished PNG/SVG/PDF, slides, architecture diagrams, GIF (headless Chromium)
- tldraw MCP — editable whiteboard `.tldr` documents
- Data charts from datasets → `data-analysis`/matplotlib/plotly, not schematic render-visual charts
- Ambiguous between tldraw and render-visual → clarify: editable canvas or final image?

## STACK.md — situational reference

Read `{{STACK}}/STACK.md` before the first work with a tool in a session (Wolfram, Manim, ParaView, tldraw, Julia, Jupyter), for keybinds/examples/links, and when visualization or update details are missing. Take only the needed tool section — do not read the whole file.

## Conventions
- All Python projects in venvs (PEP 668 protects the system Python)
- Julia via juliaup, packages in the global environment
- Wolfram: wolframscript for CLI, MCP for AI integration
- ParaView scripts in Python (`paraview.simple`)

## Package management
```bash
# Manim ({{STACK}}/manim-env)
source {{STACK}}/manim-env/bin/activate && pip install --upgrade manim manimgl
# Jupyter ({{STACK}}/jupyter-env)
source {{STACK}}/jupyter-env/bin/activate && pip install --upgrade jupyterlab
# Julia
julia -e 'using Pkg; Pkg.add("PackageName")'    # Pkg.update() to update all
# Wolfram
wolframscript -code 'PacletInstall["PackageName"]'
# Full check / update
bash {{STACK}}/scripts/check-all.sh     # everything must be ✅
bash {{STACK}}/scripts/update-all.sh
```
<!-- STACK:END -->
