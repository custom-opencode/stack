# STACK.md — full tool reference

> Paths: the stack lives wherever you cloned it (`STACK_DIR`, e.g. `~/stack`). Below, `$STACK` means that folder. Personal data lives outside the repo (`~/.stack-secrets.sh`, chmod 600).

## 1. Wolfram Language / Engine

- Free developer license. CLI: `wolframscript -code '...'`. MCP server: `Wolfram` (computation via AgentTools). Jupyter kernel: `wolframlanguage15`.
- The agent: writes `.wl` files, runs wolframscript, calls the MCP. You: run `wolframscript` interactively, view notebooks in the Wolfram desktop apps.
- License: renews every ~40 days at https://www.wolfram.com/engine/. Check: `wolframscript -code 'Print[$LicenseExpirationDate]'`; expiry tracker: `bash $STACK/scripts/check-wolfram-license.sh`. License data lives in `~/Library/Wolfram*` and survives resets. Expired → renew on the site → `wolframscript -activate` (interactive; non-interactive if `~/.stack-wolfram.conf` has WOLFRAM_ID/PASS).
- Packages: `wolframscript -code 'PacletInstall["PackageName"]'`. Docs: https://reference.wolfram.com/language/

## 2. Manim

- **Manim** (community) — primary, headless: `manim script.py SceneName` → `.mp4`/`.png` in `media/`. MCP server `manim` renders to file (temp dirs auto-clean after 1h; `cleanup_manim_temp_dir` for manual cleanup).
- **ManimGL** (3Blue1Brown) — separate interactive CLI: `manimgl script.py SceneName`; player keys: `←/→` seek, `s` frame, `w` picture, `q` quit. No MCP uses it.
- Env: `source $STACK/manim-env/bin/activate`. Update: `pip install --upgrade manim manimgl`.
- Code structure: a `Scene` class with `construct()`; `self.play(...)`, `self.wait(...)`. Links: https://docs.manim.community/ · https://github.com/3b1b/manim

## 3. ParaView

- GUI + pvpython. Auto-detect: highest version wins via `stack_highest_version_app` (`scripts/lib/common.sh`; python primary, sort -V fallback, `head -1` only last resort). Python API: `paraview.simple`.
- **MCP:** launched via `$STACK/scripts/paraview-run.sh` (referenced by the generated config) — sets PYTHONPATH/DYLD_LIBRARY_PATH and auto-starts a headless pvserver on :11111 if none is running. Works out of the box, no GUI needed.

## 3b. System tools (Docker, PostgreSQL, Playwright)

- **Docker**: `docker compose` per project; `docker-mcp` MCP = `docker mcp gateway run --profile stack` (daemon must run). Profile `stack`: postgres server; browser automation is the dedicated `playwright` MCP. Docker Desktop is installed and updated by the stack via brew cask (user disables its own auto-update). Skill: `docker-workflows`.
- **PostgreSQL**: client `psql`/`pg_dump`/`pg_restore` 19 (brew libpq, PATH via a managed .zshenv line); servers per project in docker-compose (`postgres:19`; image 18+ mounts the volume at `/var/lib/postgresql`). Skill: `postgres-workflows`.
- **Playwright**: `@playwright/mcp` (MCP, `tools.playwright.*`), chromium in ~/Library/Caches/ms-playwright; VS Code ext `ms-playwright.playwright`. Limits (honest): captchas are NOT solved — a site with a captcha is a dead end, report it to the human; mass sign-ups / bulk sends hit anti-bot walls and violate site TOS — don't automate those. When the proxy secret is configured (first-start form), the generated playwright MCP gets `--proxy-server <url>` from `~/.stack-secrets.sh` (browser traffic via the user's proxy; no secret → direct).
- Java/Maven live outside the stack — the stack watches only what it installs.
- Screenshots with the GUI visible (optional): open the GUI, File → Connect → localhost:11111, press `P` — then read `$STACK/paraview-mcp/screenshots/`.
- Shutdown: close the GUI; `kill $(pgrep -f pvserver)`.
- Direct scripting (alternative, no MCP): the agent may write `paraview.simple` scripts and run them via `pvpython`/`pvbatch` — official Kitware automation, fewer moving parts than the pvserver bridge. ParaView 6.2+ adds `pvpython -m paraview.envs` (uv-managed venvs). Use the MCP when you need visual feedback (viewport screenshots); direct scripts for batch/one-shot jobs.
- **Trame bridge (official Kitware web delivery)**: venv `$STACK/paraview-trame-env` (python3.12, NO vtk inside — conflicts with the bundled one; packages from `stack.json → python.paraview_trame_env`). Recipe, verified live: write a `@TrameApp()` script with `paraview.simple` pipeline → run `pvpython --venv $STACK/paraview-trame-env --force-offscreen-rendering script.py` → interactive web viewer + screenshot. Do NOT install trame into the ParaView bundle.
- **PyVista route**: for pure mesh analysis/plotting without ParaView, `pyvista` in jupyter-env is the fast path (3-line plots instead of VTK verboseness; renders headless).
- Choose the route: MCP (interactive viewport feedback) → trame (web delivery to the human) → PyVista (quick mesh plots) → pvpython direct (batch jobs). Trame packages update via `update-all.sh`; PyVista lives in the jupyter-env list.
- MCP tools: load_data, create_source, create_isosurface, create_slice, toggle_volume_rendering, color_by, rotate_camera, reset_camera, plot_over_line, warp_by_vector, create_streamline, get_pipeline.
- Env: `$STACK/paraview-mcp-env`. Update: `brew upgrade --cask paraview` + `pip install -U` in that env. Docs: https://docs.paraview.org/

## 4. Julia

- CLI: `julia` (via juliaup). MCP server: `julia` (persistent REPL sessions).
- 20 preinstalled packages: LinearAlgebra, SparseArrays, Plots, DifferentialEquations, StaticArrays, Optim, JuMP, IJulia, Flux, Turing, DataFrames, CSV, ForwardDiff, SymPy, SpecialFunctions, StatsBase, Distributions, Polynomials, FFTW, IterativeSolvers.
- `using Pkg; Pkg.add("Name")` · `Pkg.status()` · `Pkg.update()`. REPL keys: `]` pkg mode, `?` help, `Ctrl+D` exit. Docs: https://docs.julialang.org/

## 5. JupyterLab

- Run: `source $STACK/jupyter-env/bin/activate && jupyter-lab` (stop: Ctrl+C). Kernels: Python 3.12 + Wolfram Language 15.
- Packages: numpy, matplotlib, pandas, sympy, plotly, ipywidgets, openpyxl, markitdown, **pyvista** (mesh analysis + offscreen rendering; `pv.OFF_SCREEN = True` works headless — verified). List lives in `stack.json → python.jupyter_env`.
- Keys: `Shift+Enter` run, `A/B` cell above/below, `DD` delete, `M/Y` markdown/code, `Shift+M` merge.
- The agent writes `.ipynb`; you open and run; or the agent executes cells via MCP. Update: `pip install --upgrade jupyterlab`. Docs: https://jupyterlab.readthedocs.io/

## 6. LaTeX (MacTeX)

- `pdflatex document.tex` · bibliography: `pdflatex → bibtex → pdflatex ×2` or `latexmk document.tex`.
- VS Code LaTeX Workshop: `Cmd+L Cmd+C` compile, `Cmd+L Cmd+V` preview.
- Update: `brew upgrade --cask mactex`. Links: https://www.latex-project.org/help/documentation/ · https://en.wikibooks.org/wiki/LaTeX

## 7. VS Code

Extensions: 10 stack extensions (full list: `stack.json → vscode_extensions`; includes Jupyter, Python, Julia, LaTeX, Wolfram, Docker, Playwright). Config: `~/Library/Application Support/Code/User/settings.json`.
Keys: `Cmd+P` file, `Cmd+Shift+P` command, `` Cmd+` `` terminal, `Cmd+Shift+F` search, `Ctrl+G` line, `Alt+↑/↓` move line, `Cmd+/` comment.

## 8. OpenCode + MCP servers (16)

| Server | Function |
|:---:|:---:|
| Wolfram | Wolfram Language computation (AgentTools) |
| julia | Persistent Julia sessions |
| manim | Headless animation rendering |
| ParaView | 3D visualization (headless pvserver, §3) |
| tldraw | Whiteboard canvas, 30+ tools |
| wordcraft · gridcraft · deckcraft · pdfcraft · figcraft | Office documents via Craft Apps |
| bpmnkit | BPMN/DMN/forms MCP (`bpmn-mcp`) |
| playwright | Browser automation (chromium) |
| docker-mcp | Docker MCP gateway, profile `stack` (postgres) |
| serena | Semantic code navigation via LSP (compensates v2's dropped LSP) — persistent `serena-mcp-env` venv (no `uvx`: cold uvx start ~58s broke the first /mcps connect) |
| memory | Official reference knowledge-graph, per-project `memory.jsonl` |
| github | Official GitHub MCP (remote, Bearer GH_STACK_TOKEN) — alongside gh CLI |

- Config lives in each project's `.opencode/opencode.json` (generated by `gen-opencode-config.sh` with absolute paths); global config stays clean.
- tldraw MCP works with an in-memory document and `.tldr` files — it is NOT a live controller of an already-open desktop canvas. PNG/SVG export via `@kitschpatrol/tldraw-cli` — verify schema compatibility after CLI updates.
- Manim MCP renders headless (community `manim`); ManimGL is not used by it.
- Code diagnostics: run compilers/linters directly (`bash -n`, `python`, `npm run build`, `julia`, `pdflatex`).
- Skills: 64 in `$STACK/skills-store` (Firecrawl 37, ARIS 14, standalone 12, tldraw-offline 1) — render-visual, data-analysis, craft-office, grill-me, deep-mind, epistemic-rigor, dag-hallucination-detector, aris-research-pipeline, firecrawl-*, tldraw-offline. Research pipeline is local-only (local subagents, not independent cross-model review).
- render-visual Chromium check: `node $STACK/skills-store/render-visual/scripts/doctor.mjs` (with CHROME_PATH from Playwright cache).

## 8b. Craft Apps — office documents (ArtCraft)

Native open-source Rust apps: [getartcraft.com](https://getartcraft.com). GUI: `bash $STACK/craft-install.sh`. Headless CLI: `$STACK/craft-cli/<name>-cli`.

| App | Format | CLI | MCP |
|:---:|:---:|:---:|:---:|
| WordCraft | .docx (+.odt/.rtf/.html/.md/.tex, PDF export, APA/MLA/Chicago/IEEE citations, Zotero) | wordcraft-cli | wordcraft |
| GridCraft | .xlsx (+.csv; PivotTables, 500+ functions, charts) | gridcraft-cli | gridcraft |
| DeckCraft | .pptx (+.potx; PDF/PNG/GIF export) | deckcraft-cli | deckcraft |
| PdfCraft | .pdf (merge/split/protect/comments) | pdfcraft-cli | pdfcraft |
| FigCraft | UI/prototypes (.figcraft; PNG/SVG export) | figcraft-cli | figcraft |

```bash
$STACK/craft-cli/wordcraft-cli convert report.docx report.pdf
$STACK/craft-cli/wordcraft-cli inspect report.docx     # structure as JSON
$STACK/craft-cli/wordcraft-cli commands --json         # all app commands
# Live mode (agent edits a document in an open window):
/Applications/WordCraft.app/Contents/MacOS/wordcraft --control 7981
# ports: wordcraft 7981 · gridcraft 7982 · deckcraft 7983 · pdfcraft 7984 · figcraft 7985
```

Craft Apps update via `craft-install.sh` (GitHub releases are the source of truth). Final office deliverables go through Craft Apps, not python scripts. `.tex` compilation stays pdflatex. Detailed agent workflow: the `craft-office` skill.

## Network (proxy.sh)

Proxy (configured by the user in the first-start form, secrets in `~/.stack-secrets.sh`) is sourced in `.zshrc` (STACK_PROXY_*); local stack traffic (all MCP, localhost) goes direct (no_proxy).

```bash
bash $STACK/scripts/proxy.sh status    # routes state
bash $STACK/scripts/proxy.sh git on    # git → github via proxy (off = direct)
bash $STACK/scripts/proxy.sh test      # live test + external IP
bash $STACK/scripts/proxy.sh expiry    # subscription expiry
```

If the network is down from the terminal — VPN client (fake-IP) or a dead proxy: run `proxy.sh test` first, then check the VPN.

## First-start data checklist (agent-driven)

After `setup.sh` the stack needs **personal** data — deliberately never in the repo. The AI agent leads this (see AGENTS.md "FIRST START"): it asks for the proxy line (`host:port:login:password`), git identity, optional Wolfram ID, writes `$STACK/first-start.txt`, runs `apply-first-start.sh`, verifies `proxy.sh test`. What only the user can do: sudo password prompts, browser logins (gh device, Firecrawl, Wolfram sign-in), and model-provider auth in OpenCode itself.

## Migrate to a new machine

Full reinstall scenario: new Mac → clone → restore personal data → setup → check.

```bash
# — on the OLD machine (before wiping) —
cd $STACK && bash $STACK/scripts/export-personal.sh            # → ~/stack-personal-backup-YYYY-MM-DD/
cp -R ~/stack-personal-backup-* /Volumes/<drive>/   # or AirDrop / private cloud

# — on the NEW machine —
git clone https://github.com/custom-opencode/stack.git && cd stack
bash scripts/import-personal.sh <backup-folder>     # registry, form, secrets, ~/skills
bash scripts/setup.sh                               # 13 steps: brew, repos, venvs, skills, config
bash scripts/sync-agents.sh --prune                 # drop registry entries dead on this machine
bash scripts/check-all.sh                           # everything must be ✅
```

**Transfers automatically:** project registry, first-start form, `~/.stack-secrets.sh` (chmod 600 re-applied), `~/skills/` (tldraw-offline helper).

**Activates anew on this machine (expected, not bugs):**
- **Wolfram license data** (`~/Library/Wolfram*`) — re-activate with `wolframscript -activate`; the credentials are in the restored form, ~40-day cycle renews on the site
- **Playwright chromium + tldraw's pinned Chrome** — downloaded by setup/update (`chrome-version.sh` pins the matching version)
- **`~/.aris/`** ARIS state — recreated by the ARIS skills on first use
- **venv'ы, craft-cli, caches (~4 GB)** — deliberately NOT backed up: rebuilt fresh by `setup.sh` (fresh versions, clean state); only personal data (~KB) travels in the backup

**Degradation between export and import:** the proxy subscription may expire while in transit — `import-personal.sh` runs the expiry check and prints the next step; `proxy.sh test` after setup confirms the route.

## Global bootstrap (`/stack-connect`)

The stack stays project-scoped; the ONLY global artifact is one slash-command installed by `bash scripts/global-bootstrap.sh` (`--remove` to uninstall): `/stack-connect` in ANY OpenCode session runs `new-project.sh` on the active folder (stack path baked in at generation; `sync-agents.sh` rewrites it on move). Then start a NEW session in that folder — the full layer (16 MCP, skills, AI department) loads on session start.

**Dormant skills:** GPU/external-MCP ARIS skills (`run-experiment`, `experiment-queue`, `training-check`, `ablation-planner`) carry `metadata.opencode/autoinvoke: false` (injected by `sync-aris.sh`) — registered and explicitly loadable by ID, never auto-picked by the model.

## AI team (multi-agent)

The stack ships an AI department (OpenCode V2 agents; source of truth: `stack.json → agents` + `agents/*.md`). `gen-opencode-config.sh`/`sync-agents.sh` render them into every attached project's `.opencode/agents/` (with `{{STACK}}` substituted); OpenCode watches config live — agent updates apply without a restart.

| Agent | Mode | Role |
|---|---|---|
| `lead` | primary | Orchestrates: decompose → delegate → verify → report |
| `implementer` | subagent | Code/edits for assigned tasks |
| `reviewer` | subagent | Read-only adversarial review (CLEAN / FIX-REQUIRED) |
| `tester` | subagent | Tests/linters/builds with evidence, no edits |
| `researcher` | subagent | Docs/web research, cited or [ESTIMATION] |

Ritual slash-commands (rendered into each project's `.opencode/commands/`): `/team/delegate <task>` (full department cycle via lead), `/team/review` (background adversarial review of the current diff, with `git diff` injected), `/team/verify` (background tester), `/team/audit` (background stack health suite). New sessions in a project start with the **lead** agent by default (`default_agent`).

Workflow for the agent: load the `ai-team` skill. The human (Director) sets goals in chat and works in GUI tools in parallel; role models are pinned per role in the manifest (`stack.json → agents.model` — single source of truth, injected at render; a role without an entry inherits the session's model). Permission hierarchy is enforced by V2 agent permissions (lead has a `subagent` allow-list; reviewer/tester/researcher deny `edit`; implementer/lead-family deny spawning children). Every role carries a "thinking policy" (mandatory categorical skills) and a "skill kit" (its domain skills).

## Weekly reminder (optional)

`bash $STACK/scripts/install-reminder.sh` installs a launchd job (Mondays 10:00) that runs `ecosystem-watch.sh` (read-only) and posts a macOS notification when the report has ⬆️/❌/⚠️ rows. `--remove` uninstalls. This is a reminder, not a daemon — the no-daemons philosophy covers actors, not notifiers.

## Common commands

```bash
cd $STACK && bash scripts/ecosystem-watch.sh # freshness/expiry report vs official upstreams (read-only)
cd $STACK && bash scripts/update-all.sh      # update everything (16 steps, see below)
cd $STACK && bash scripts/check-all.sh       # health check — everything must be ✅
bash scripts/worktree-overlay.sh <path>      # new worktree with the stack layer overlaid (run from any project folder)
```

`update-all.sh` covers: Homebrew packages + cleanup · brew casks (GUI apps; running apps are skipped, not killed) · Apple CLT/system updates (sudo) · external MCP repos · tldraw-mcp build · Python venvs (manim/jupyter/paraview/julia) · npm global CLIs + Chrome for tldraw · VS Code extensions · skills (ARIS + standalone) · Julia packages · Wolfram paclets · Craft Apps versions + headless CLIs · projects sync · expiry report (proxy, Wolfram).

## Change rules (short)

1. **Check**: `bash -n <script>.sh` + `bash $STACK/scripts/check-all.sh` (the agent does this automatically)
2. **Idempotency**: re-running any script must be safe — always
3. **Secrets**: never in the repo — templates only; personal data in `~/.stack-secrets.sh` / `.zshrc` (chmod 600)
4. **Path-agnostic**: scripts self-locate their root; no hardcoded `$HOME/stack` in code; project configs get absolute paths; `AGENTS.template.md` (with `{{STACK}}`) is the source, `AGENTS.md` is a committed bootstrap replaced by a generated local render
5. **Consistent docs**: CLI/MCP/skills/step counters match across README, AGENTS.template.md, STACK.md
6. **Manifest**: components are declared in `stack.json` (MCP servers — the OpenCode config is generated from it; brew/npm lists; craft apps). To add/remove a component, change the manifest and the relevant script together; `check-docs.sh` validates the manifest
7. **One PR = one logical change**
