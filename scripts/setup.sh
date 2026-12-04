#!/bin/bash
set -euo pipefail

# Platform gate (H3): the stack targets macOS — brew paths, casks, ParaView
# app detection all assume it. Fail EARLY, in plain words, before any step.
if [ "$(uname)" != "Darwin" ]; then
    echo "❌ the stack targets macOS (Apple Silicon) — see README.md"
    exit 1
fi
case "$(uname -m)" in
    arm64)  ;;
    x86_64) echo "⚠️ Apple Silicon recommended — running on x86_64 at your own risk" ;;
    *)      echo "❌ unsupported architecture: $(uname -m) — the stack targets macOS (Apple Silicon)"; exit 1 ;;
esac

STACK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Maintenance monopoly: setup mutates brew/npm state like update-all.sh —
# must not run in parallel with any other maintenance script (audit A1).
source "$STACK_DIR/scripts/lib/common.sh"
stack_lock_acquire

# venvs are created with python3.12 (brew installs python@3.12) — fail EARLY
# with a clear hint instead of a confusing "venv: command not found" later (D3)
command -v python3.12 >/dev/null 2>&1 || {
    echo "❌ python3.12 not found — install python@3.12 first: brew install python@3.12"
    exit 1
}

# Network: if the first-start data exists, route downloads through the proxy
# (the whole first-start flow exists BECAUSE the network needs it — audit A1)
if [ -f "$HOME/.stack-secrets.sh" ]; then
    # shellcheck disable=SC1091
    source "$STACK_DIR/scripts/proxy.sh" || true
    "$STACK_DIR/scripts/proxy.sh" git on >/dev/null 2>&1 || true
fi





echo "============================================"
echo "  Stack installation"
echo "============================================"
echo ""

# ═══════════════════════════════════════
# 0. AGENTS.md RENDER
# ═══════════════════════════════════════

# The committed AGENTS.md is a thin bootstrap for the agent on a fresh clone.
# Render the real instructions immediately, so they exist from minute one —
# the full sync into projects happens later (step 14/15 of update-all.sh,
# or scripts/sync-agents.sh).
echo ">>> 0/13 AGENTS.md render..."
if [ -f "$STACK_DIR/AGENTS.template.md" ]; then
    sed "s|{{STACK}}|$STACK_DIR|g" "$STACK_DIR/AGENTS.template.md" > "$STACK_DIR/AGENTS.md"
    # Local render of a tracked file — hide it from git status
    git -C "$STACK_DIR" update-index --skip-worktree AGENTS.md 2>/dev/null || true
    echo "  AGENTS.md rendered from AGENTS.template.md"
else
    echo "  ⚠️ AGENTS.template.md not found — keeping the bootstrap AGENTS.md"
fi

# ═══════════════════════════════════════
# 1. SYSTEM DEPENDENCIES
# ═══════════════════════════════════════

echo ">>> 1/13 Homebrew..."
# Manifest of what was already installed before the stack — teardown.sh uses it
# to uninstall ONLY what the stack added (brew leaves list, formulae + casks).
if ! command -v brew &>/dev/null; then
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    # A fresh install is not on PATH yet (Apple Silicon: /opt/homebrew/bin)
    if [ -x /opt/homebrew/bin/brew ]; then eval "$(/opt/homebrew/bin/brew shellenv)";
    elif [ -x /usr/local/bin/brew ]; then eval "$(/usr/local/bin/brew shellenv)"; fi
fi
# Pre-install manifest AFTER brew is guaranteed present but BEFORE any install in
# this run (audit A3: capturing it after install would mark stack packages as
# "pre-stack" and teardown --deep would uninstall the stack's own formulas)
if [ ! -f "$STACK_DIR/.brew-pre-manifest.txt" ]; then
    { brew list --formula; echo "── casks:"; brew list --cask; } > "$STACK_DIR/.brew-pre-manifest.txt" 2>/dev/null
    echo "  Pre-install manifest saved (.brew-pre-manifest.txt)"
fi

echo ">>> Homebrew packages..."
# Package lists come from stack.json (the manifest is the single source of
# truth; it is written in canonical single-line JSON — checked by check-docs.sh)
manifest_list() { # $1 = dotted key path (e.g. brew.formulae, python.jupyter_env)
    python3 - "$STACK_DIR/stack.json" "$1" <<PYHELP
import json, sys
d = json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."):
    d = d[k]
print(" ".join(v.strip('"') for v in d))
PYHELP
}
BREW_FORMULAE=$(manifest_list brew.formulae)
for p in $BREW_FORMULAE; do
    brew install "$p" >/dev/null 2>&1 && echo "  ✅ brew: $p" || echo "  ⚠️ brew: $p failed (renamed upstream?) — continue with the rest"
done

# GUI applications and large packages — official brew casks (auto-updated by cask).
# Guard: if an app was already installed manually (not via cask) — skip the cask,
# to avoid two copies (e.g. ParaView-6.2.0-RC1.app + ParaView.app).
echo ">>> Brew casks (GUI): $(python3 -c "import json; print(' '.join(c['name'] for c in json.load(open('$STACK_DIR/stack.json'))['brew']['casks']))" 2>/dev/null)..."
# python parse — format-agnostic (audit: grep pattern drifted from manifest and
# silently skipped ALL casks on fresh install)
CASKS=$(python3 -c "import json; print('\n'.join(f\"{c['name']} {c['app_glob']}\" for c in json.load(open('$STACK_DIR/stack.json'))['brew']['casks']))" 2>/dev/null)
[ -n "$CASKS" ] || echo "  ⚠️ casks parse produced nothing — manifest 'casks' broken? (audit)"
while IFS=' ' read -r cask appdir; do
    [ -n "$cask" ] && [ -n "$appdir" ] || continue
    if brew list --cask "$cask" &>/dev/null; then
        echo "  $cask: already installed (cask)"
    elif ls -d /Applications/"$appdir"* >/dev/null 2>&1; then
        echo "  $cask: app already installed manually — skipping cask (remove the manual copy if you want auto-updates)"
    elif brew install --cask "$cask" >/dev/null 2>&1; then
        echo "  $cask: ✅"
    else
        echo "  $cask: ⚠️ not installed — install manually: brew install --cask $cask"
    fi
done <<< "$CASKS"

# Conditional casks from the manifest (name + human 'when' condition → CLI check)
COND_CASKS=$(python3 -c "
import json
d = json.load(open('$STACK_DIR/stack.json'))['brew'].get('casks_conditional', [])
print('\n'.join(f\"{c['name']}|{c.get('when','')}\" for c in d))" 2>/dev/null)
while IFS='|' read -r cask when; do
    [ -n "$cask" ] || continue
    # generic check: the condition mentions a CLI name; probe it
    CLI=$(echo "$when" | grep -o '[a-z][a-z-]* CLI' | head -1 | cut -d' ' -f1)
    [ -n "$CLI" ] && command -v "$CLI" &>/dev/null && { echo "  $cask: not needed ($when already satisfied)"; continue; }
    if brew list --cask "$cask" &>/dev/null; then
        echo "  $cask: already installed (cask)"
    elif brew install --cask "$cask" >/dev/null 2>&1; then
        echo "  $cask: ✅"
    else
        echo "  $cask: ⚠️ not installed — install manually: brew install --cask $cask"
    fi
done <<< "$COND_CASKS"

# OpenCode — official tap from the manifest (update-all.sh updates the same package)
OC_TAP=$(tr -d '\n\t ' < "$STACK_DIR/stack.json" | grep -o '"opencode":{"brew":"[^"]*"' | sed 's/.*"brew":"//; s/"//')
OC_TAP_NAME="${OC_TAP%%/*}"; OC_PKG="${OC_TAP#*/}"
if ! command -v opencode &>/dev/null; then
    brew tap "$OC_TAP_NAME" >/dev/null 2>&1
    if brew install "$OC_TAP/$OC_PKG" >/dev/null 2>&1; then
        echo "  opencode: ✅"
    else
        echo "  opencode: ⚠️ install manually: brew install $OC_TAP (or https://opencode.ai)"
    fi
else
    echo "  opencode: already installed"
fi

# Julia — via juliaup (not brew-julia: all the documentation and check-all.sh
# expect ~/.juliaup/bin). release = current stable version.
juliaup add release 2>/dev/null || echo "  Julia release already installed"
juliaup default release 2>/dev/null || echo "  Julia default already configured"

# Stack networking: .zshrc must source proxy.sh (proxy from the user's config).
# Only this line is managed — the rest of the user's .zshrc is untouched.
# The stack requires zsh: without it .zshrc is never read at all.
if command -v zsh &>/dev/null; then
    [ -f "$HOME/.zshrc" ] || touch "$HOME/.zshrc"
    if ! grep -q "stack/scripts/proxy.sh" "$HOME/.zshrc" 2>/dev/null; then
        # Unquoted heredoc: $STACK_DIR is substituted NOW with the real path
        # (a literal "$STACK_DIR" in .zshrc resolves to nothing in zsh and
        # breaks `source /proxy.sh` on every terminal start).
        cat >> "$HOME/.zshrc" << PROXYBLOCK

# === Stack network (managed; details: $STACK_DIR/scripts/proxy.sh) ===
source "$STACK_DIR/scripts/proxy.sh"
# === End Stack network ===
PROXYBLOCK
        echo "  .zshrc: added source proxy.sh (restart the terminal)"
    else
        echo "  .zshrc: proxy.sh already connected"
    fi
else
    echo "  ⚠️ zsh not found — proxy block not added (the stack assumes zsh as the shell)"
fi

# Wolfram AgentTools (paclet) — immediately if Wolfram Engine is already installed;
# otherwise it will be installed by update-all.sh (step 12) after manual Wolfram install.
if ! command -v wolframscript &>/dev/null; then
    # audit A4: the cask does not symlink wolframscript onto PATH — if the app
    # bundle exists, expose it explicitly so the paclet step can run
    WS=$(ls -t /Applications/Wolfram*.app/Contents/MacOS/wolframscript \
           /Applications/Wolfram*.app/Contents/Resources/Wolfram\ Player.app/Contents/MacOS/wolframscript \
         2>/dev/null | head -1)
    if [ -n "$WS" ] && [ -x "$WS" ]; then
        BIN_DIR=$(dirname "$WS")
        case ":$PATH:" in *":$BIN_DIR:"*) ;; *) export PATH="$BIN_DIR:$PATH";; esac
        echo "  wolframscript exposed from bundle: $BIN_DIR"
    fi
fi
if command -v wolframscript &>/dev/null; then
    wolframscript -code 'PacletInstall["Wolfram/AgentTools"]' >/dev/null 2>&1 \
        && echo "  Wolfram AgentTools: installed" \
        || echo "  Wolfram AgentTools: not installed (retry via update-all.sh)"
else
    echo "  Wolfram Engine not yet installed — AgentTools will be installed in update-all.sh"
fi

# ═══════════════════════════════════════
# 2. EXTERNAL MCP REPOSITORIES
# ═══════════════════════════════════════

echo ">>> 2/13 Cloning MCP servers..."
cd "$STACK_DIR"

clone_if_missing() {
    local url=$1 dir=$2
    if [ ! -d "$dir" ]; then
        git clone --depth 1 "$url" "$dir"
    else
        echo "  $dir already exists, skipping"
    fi
}

clone_if_missing https://github.com/llnl/paraview_mcp.git          paraview-mcp
clone_if_missing https://github.com/abhiemj/manim-mcp-server.git    manim-mcp
clone_if_missing https://github.com/aplavin/julia-mcp.git           julia-mcp
clone_if_missing https://github.com/AndresMuelas2004/tldraw-mcp-server.git tldraw-mcp
clone_if_missing https://github.com/wanshuiyin/Auto-claude-code-research-in-sleep.git aris-research-repo
clone_if_missing https://github.com/WolframResearch/WolframLanguageForJupyter.git WolframLanguageForJupyter

# ═══════════════════════════════════════
# 3. PYTHON VENV
# ═══════════════════════════════════════

echo ">>> 3/13 Python venv..."

create_venv() {
    local name=$1; shift
    local dir="$STACK_DIR/$name"
    if [ ! -d "$dir" ]; then
        python3.12 -m venv "$dir"
    fi
    source "$dir/bin/activate"
    pip install --upgrade pip || true
    # a failed install must not kill the whole setup (set -e): report and continue
    pip install "$@" || echo "  $name: ⚠️ pip install failed (network?) — retry: source $dir/bin/activate && pip install $*"
    deactivate
    echo "  $name ready"
}

create_venv manim-env $(manifest_list python.manim_env)
# package lists come from the manifest (no hardcode)
JUPYTER_PKGS=$(manifest_list python.jupyter_env)
create_venv jupyter-env $JUPYTER_PKGS

# ParaView trame bridge venv: official Kitware recipe — python3.12 (same minor
# as the ParaView bundle), NEVER installs vtk (conflicts with the bundled one).
# Packages from the manifest; a standalone venv (no pip-in-bundle hacks).
TRAME_PKGS=$(manifest_list python.paraview_trame_env)
if [ ! -d "$STACK_DIR/paraview-trame-env" ]; then
    python3.12 -m venv "$STACK_DIR/paraview-trame-env"
fi
"$STACK_DIR/paraview-trame-env/bin/pip" install -q --upgrade pip 2>/dev/null || true
"$STACK_DIR/paraview-trame-env/bin/pip" install -q $TRAME_PKGS \
    && echo "  paraview-trame-env ready (trame bridge; run: pvpython --venv $STACK_DIR/paraview-trame-env)" \
    || { echo "  paraview-trame-env: ⚠️ pip install failed — retry: \"$STACK_DIR/paraview-trame-env/bin/pip\" install $TRAME_PKGS"; rm -rf "$STACK_DIR/paraview-trame-env"; }

# ParaView MCP venv
if [ ! -d "$STACK_DIR/paraview-mcp-env" ]; then
    python3.12 -m venv "$STACK_DIR/paraview-mcp-env"
fi
source "$STACK_DIR/paraview-mcp-env/bin/activate"
pip install --upgrade pip
if [ -f "$STACK_DIR/paraview-mcp/requirements.txt" ]; then
    pip install -r "$STACK_DIR/paraview-mcp/requirements.txt"
else
    echo "  ⚠️ paraview-mcp/requirements.txt missing (upstream changed?) — re-clone"
fi
pip install $(manifest_list python.paraview_mcp_env)
deactivate
echo "  paraview-mcp-env ready"
# ParaView MCP patches (see AGENTS.md, «Known MCP fixes»):
# 1) FastMCP API: system_prompt → instructions (mcp 1.x)
# 2) pvpython's bundled typing_extensions is too old for anyio — fresh copy in the repo dir
sed -i '' 's/FastMCP("ParaView", system_prompt=default_prompt)/FastMCP("ParaView", instructions=default_prompt)/' \
    "$STACK_DIR/paraview-mcp/paraview_mcp_server.py" || true
if grep -q 'system_prompt=default_prompt' "$STACK_DIR/paraview-mcp/paraview_mcp_server.py" 2>/dev/null; then
    echo "  ⚠️ ParaView MCP patch not applied (upstream signature changed) — the server may fail; check paraview_mcp_server.py"
fi
# 3) logs live in the stack, not in $HOME: log_dir honors PARAVIEW_LOG_DIR,
#    defaults to <clone>/logs
sed -i '' 's|log_dir = Path.home() / "paraview_logs"|log_dir = Path(os.environ.get("PARAVIEW_LOG_DIR", str(Path(__file__).resolve().parent / "logs")))|' \
    "$STACK_DIR/paraview-mcp/paraview_mcp_server.py" || true
PV_SITES="$("$STACK_DIR/paraview-mcp-env/bin/python" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])' 2>/dev/null)"
# fallback via glob, not a pinned 3.12 literal (reviewer D3)
PV_SITES_FB="$(ls -d "$STACK_DIR/paraview-mcp-env"/lib/python3.*/site-packages 2>/dev/null | head -1)"
cp "${PV_SITES:-$PV_SITES_FB}/typing_extensions.py" \
    "$STACK_DIR/paraview-mcp/typing_extensions.py" 2>/dev/null || true

# Julia MCP venv
if [ ! -d "$STACK_DIR/julia-mcp-env" ]; then
    python3.12 -m venv "$STACK_DIR/julia-mcp-env"
fi
source "$STACK_DIR/julia-mcp-env/bin/activate"
pip install --upgrade pip
pip install $(manifest_list python.julia_mcp_env)
deactivate
echo "  julia-mcp-env ready"

# Serena MCP venv: persistent install instead of `uvx` per session — cold uvx
# start (~1 min: git clone via proxy + 79 packages) broke the first /mcps
# connect (task E1-E3). NOT version-pinned: dev build from git; uv metadata
# name is serena-agent, the CLI binary is `serena`. Idempotent: existing venv
# with a working binary is left alone (update-all.sh refreshes it).
if [ -x "$STACK_DIR/serena-mcp-env/bin/serena" ] \
   && "$STACK_DIR/serena-mcp-env/bin/serena" --help >/dev/null 2>&1; then
    echo "  serena-mcp-env: already installed"
else
    [ -d "$STACK_DIR/serena-mcp-env" ] || python3.12 -m venv "$STACK_DIR/serena-mcp-env"
    if uv pip install --python "$STACK_DIR/serena-mcp-env/bin/python" "$(manifest_list python.serena_env)" >/dev/null 2>&1; then
        echo "  serena-mcp-env ready (persistent venv, no uvx cold start)"
    else
        echo "  serena-mcp-env: ⚠️ install failed (proxy/network?) — retry: uv pip install --python $STACK_DIR/serena-mcp-env/bin/python \"serena-agent @ git+https://github.com/oraios/serena\""
    fi
fi

# ═══════════════════════════════════════
# 4. NODE.JS DEPENDENCIES
# ═══════════════════════════════════════

echo ">>> 4/13 tldraw MCP..."
cd "$STACK_DIR/tldraw-mcp"
npm install
npm run build

# ═══════════════════════════════════════
# 5. GLOBAL CLIs
# ═══════════════════════════════════════

echo ">>> 5/13 CLI tools..."

echo "  Firecrawl CLI..."
npx -y firecrawl-cli@latest init -y --browser || echo "  Firecrawl: init skipped (run manually: firecrawl init)"

# Firecrawl skills: installed into global directories; moved into
# skills-store by the consolidation (step 9)
firecrawl setup skills >/dev/null 2>&1 || true
firecrawl setup build >/dev/null 2>&1 || true
firecrawl setup workflows >/dev/null 2>&1 || true

echo "  tldraw CLI..."
npm install -g --allow-scripts=puppeteer "@kitschpatrol/tldraw-cli@latest"

# npm globals from the manifest — python parse (single source of truth;
# grep-parsers drifted from the manifest before — audit A4)
NPM_GLOBALS="$(manifest_list npm.global)"
for pkg in $NPM_GLOBALS; do
    if npm ls -g "$pkg" >/dev/null 2>&1; then
        echo "  $pkg: already installed"
    else
        npm install -g --allow-scripts=puppeteer "$pkg@latest" >/dev/null 2>&1 \
            && echo "  $pkg: ✅" || echo "  $pkg: ⚠️ failed — run: npm i -g $pkg"
    fi
done

# ═══════════════════════════════════════
# 6. BROWSER FOR RENDERS
# ═══════════════════════════════════════

echo ">>> 6/13 Browser for render-visual and tldraw export..."
echo "  Installing Playwright Chromium..."
npx -y playwright install chromium 2>/dev/null || echo "  Playwright: install manually (npx playwright install chromium)"
echo "  Installing Puppeteer Chrome..."
CHROME_VER=$(bash "$STACK_DIR/scripts/chrome-version.sh" 2>/dev/null)
if [ -n "$CHROME_VER" ]; then
    npx -y puppeteer browsers install "chrome@$CHROME_VER" 2>/dev/null || echo "  Puppeteer: install manually (npx puppeteer browsers install chrome@$CHROME_VER)"
else
    echo "  tldraw-cli not installed — Chrome skipped (will be installed on update)"
fi

# ═══════════════════════════════════════
# 7. CRAFT APPS CLI (office documents)
# ═══════════════════════════════════════

echo ">>> 7/13 Craft Apps CLI (headless, for the wordcraft/gridcraft/deckcraft/pdfcraft/figcraft MCP servers)..."
mkdir -p "$STACK_DIR/craft-cli"
CRAFT_REPOS=$(manifest_list craft_apps)
# Fallback in case the GitHub API is unavailable (update-all.sh will
# upgrade to the current versions itself later).
# python dict parse, "name=ver" lines — sed/grep over nested JSON was fragile (audit A4)
CRAFT_FALLBACK=$(python3 -c "import json; d=json.load(open('$STACK_DIR/stack.json'))['craft_cli_fallback']; print('\n'.join(f'{k}={v}' for k, v in d.items()))" 2>/dev/null)
for name in $CRAFT_REPOS; do
    ver=$(curl -s --max-time 20 "https://api.github.com/repos/storytold/$name/releases/latest" \
        | grep -o '"tag_name": "[^"]*"' | cut -d'"' -f4 | sed 's/^v//')
    [ -z "$ver" ] && ver=$(printf '%s' "$CRAFT_FALLBACK" | tr ' ' '\n' | grep "^$name=" | cut -d= -f2)
    [ -z "$ver" ] && { echo "  $name-cli: could not determine version, skipping"; continue; }
    BIN="$STACK_DIR/craft-cli/$name-cli"
    if [ ! -e "$BIN" ]; then
        # Asset name from the release itself (survives artifact renames),
        # template name only as fallback
        ASSET=$(curl -s --max-time 20 "https://api.github.com/repos/storytold/$name/releases/latest" \
            | grep -o '"name": "[^"]*"' | cut -d'"' -f4 | grep -iE "$name-cli.*macos.*\.zip$" | head -1)
        [ -z "$ASSET" ] && ASSET="$name-cli-$ver-macos-universal.zip"
        TMPZIP="/tmp/$name-cli-$ver.zip"
        curl -sfL --max-time 600 -o "$TMPZIP" \
            "https://github.com/storytold/$name/releases/download/v$ver/$ASSET" \
        && rm -rf "$STACK_DIR/craft-cli/${ASSET%.zip}" \
        && unzip -q -o "$TMPZIP" -d "$STACK_DIR/craft-cli/" \
        && ln -sfn "${ASSET%.zip}/$name-cli" "$BIN" \
        && chmod +x "$STACK_DIR/craft-cli/${ASSET%.zip}/$name-cli" \
        && echo "  $name-cli: installed (v$ver)" \
        || echo "  $name-cli: download failed (download $name-cli-*.zip from github.com/storytold/$name/releases)"
        rm -f "$TMPZIP"
    else
        echo "  $name-cli: already present"
    fi
done
echo "  GUI apps (WordCraft, GridCraft, DeckCraft, PdfCraft, FigCraft): bash $STACK_DIR/scripts/craft-install.sh — see README «Manual steps»"
echo ""

# ═══════════════════════════════════════
# 8. VS CODE EXTENSIONS
# ═══════════════════════════════════════

echo ">>> 8/13 VS Code extensions..."
if command -v code &>/dev/null; then
    # Stack extensions: file viewing (.tldr, .ipynb, .tex, .wl, .jl, .py)
    # and language support. code --install-extension is idempotent.
    VSCODE_EXTS=$(manifest_list vscode_extensions)
    for ext in $VSCODE_EXTS; do
        code --install-extension "$ext" --force >/dev/null 2>&1 \
            && echo "  $ext: ✅" \
            || echo "  $ext: ⚠️ failed to install (check the VS Code CLI)"
    done
    # VSIX extensions: not on a marketplace — downloaded from GitHub Releases
    # (list from stack.json: name, repo, tag, asset). Idempotent.
    if python3 -c "import json; assert json.load(open('$STACK_DIR/stack.json'))['vsix_extensions']" 2>/dev/null; then
        # proxy: release assets come from github.com
        [ -f "$HOME/.stack-secrets.sh" ] && source "$HOME/.stack-secrets.sh" >/dev/null 2>&1 && \
            export http_proxy HTTP_PROXY https_proxy HTTPS_PROXY all_proxy 2>/dev/null
        python3 -c "
import json
for e in json.load(open('$STACK_DIR/stack.json'))['vsix_extensions']:
    print(e['tag'] + '|' + e['asset'] + '|' + e['name'] + '|' + e['repo'])" | while IFS='|' read -r tag asset extname repo; do
            if code --list-extensions 2>/dev/null | grep -q "^$extname$"; then
                echo "  $extname: ✅ already installed"
            else
                TMPVSIX=$(mktemp -d)/$asset
                if curl -sL --max-time 180 -o "$TMPVSIX" \
                    "https://github.com/$repo/releases/download/$tag/$asset" \
                    && code --install-extension "$TMPVSIX" >/dev/null 2>&1; then
                    echo "  $extname: ✅ installed from $tag"
                else
                    echo "  $extname: ⚠️ failed to download/install $asset from $repo ($tag)"
                fi
            fi
        done
    fi
else
    echo "  VS Code CLI (code) not found — skipping (install VS Code and re-run)"
fi
echo ""

# ═══════════════════════════════════════
# 9. SKILLS (store: $STACK_DIR/skills-store)
# ═══════════════════════════════════════

echo ">>> 9/13 Skills (assemble into $STACK_DIR/skills-store)..."
# Firecrawl skills were installed by firecrawl-cli init (step 5) — moved
# into the store. Global skill directories are emptied: skills are visible
# only in projects (attached via skills.paths in the config).
if [ -d "$STACK_DIR/aris-research-repo" ]; then
    bash "$STACK_DIR/scripts/sync-aris.sh" || echo "  ARIS: sync skipped"
else
    echo "  ARIS: clone not found, skipping"
fi
bash "$STACK_DIR/scripts/consolidate-skills.sh"

# ═══════════════════════════════════════
# 10. JULIA PACKAGES
# ═══════════════════════════════════════

echo ">>> 10/13 Julia packages..."
julia -e '
using Pkg
Pkg.add([
    "LinearAlgebra", "SparseArrays", "Plots", "DifferentialEquations",
    "StaticArrays", "Optim", "JuMP", "IJulia", "Flux", "Turing",
    "DataFrames", "CSV", "ForwardDiff", "SymPy", "SpecialFunctions",
    "StatsBase", "Distributions", "Polynomials", "FFTW", "IterativeSolvers"
])
' 2>/dev/null || echo "  Julia: package install skipped (retry manually: julia → Pkg.add(...))"

# ═══════════════════════════════════════
# 11. OPENCODE CONFIG (project)
# ═══════════════════════════════════════

echo ">>> 11/13 Generating the OpenCode config..."
# The stack is attached ONLY in projects: the config is written to
# .opencode/opencode.json of the stack folder. Projects get the same config
# via sync-agents.sh and new-project.sh. The global ~/.config/opencode is used
# only for client settings (permission), NOT for MCP/skills.
bash "$STACK_DIR/scripts/gen-opencode-config.sh" "$STACK_DIR"

# ═══════════════════════════════════════
# 11b. GITHUB CLI + GLOBAL CLIENT CONFIG
# ═══════════════════════════════════════

echo ">>> 11b/13 GitHub CLI (scopes) and permission config..."
# The gh token needs full scopes — without them the agent cannot make PRs,
# delete/move repos, or work with organizations. Login is interactive and
# done ONCE per machine (the token lives in the keyring and survives restarts).
if ! command -v gh >/dev/null 2>&1; then
    echo "  gh not found, skipping"
elif ! gh auth status >/dev/null 2>&1; then
    echo "  gh not authenticated — starting login (once per machine)..."
    gh auth login -h github.com -p ssh -s repo -s workflow -s read:org || \
        echo "  ⚠️ login not completed — run later: gh auth login -s repo,workflow,read:org"
elif ! gh auth status 2>&1 | grep -q "admin:org"; then
    echo "  token present but scopes incomplete — extending (device-flow)..."
    gh auth refresh -h github.com -s admin:org -s workflow || \
        echo "  ⚠️ failed — run later: gh auth refresh -s admin:org -s workflow"
else
    echo "  gh: authenticated, scopes complete"
fi
# Global OpenCode client config: permission allow — the agent is not asked
# to click "allow" on every action (these are client settings, not MCP/skills).
# V2 `permissions` rule-list syntax (last-match-wins); the V1 "permission" map
# is deprecated. Semantics unchanged: allow everything by default.
OC_DIR="$HOME/.config/opencode"; mkdir -p "$OC_DIR"
OC_CONF="$OC_DIR/opencode.jsonc"
if [ ! -f "$OC_CONF" ]; then
    cat > "$OC_CONF" << 'EOF'
{
  "$schema": "https://opencode.ai/config.json",
  "permissions": [
    { "action": "edit", "resource": "*", "effect": "allow" },
    { "action": "webfetch", "resource": "*", "effect": "allow" },
    { "action": "shell", "resource": "*", "effect": "allow" }
  ]
}
EOF
    echo "  $OC_CONF: created (permissions: allow, V2 list syntax)"
else
    echo "  $OC_CONF: already exists, not touching"
fi
# Policies: hard-deny the irreversible (full-rights PAT 'stack-agent 1' exists;
# policies cannot be disabled by repo configs or plugins — compensating control)
python3 - "$OC_CONF" << 'PYPOL'
import json, sys
path = sys.argv[1]
conf = json.load(open(path))
pol = [
  {"action": "shell", "resource": "gh repo delete *", "effect": "deny"},
  {"action": "shell", "resource": "gh api -X DELETE repos/*", "effect": "deny"},
  {"action": "github_delete_*", "resource": "*", "effect": "deny"}
]
if "policies" not in conf:
    conf["policies"] = pol
    open(path, "w").write(json.dumps(conf, indent=2, ensure_ascii=False) + "\n")
    print("  policies: irreversible-destruction hard-deny installed")
PYPOL

# ═══════════════════════════════════════
# 12. CHECK
# ═══════════════════════════════════════

echo ""
echo ">>> 12/13 System tools: Docker MCP profile + Playwright browsers + psql PATH..."
# Docker MCP: catalog + profile with servers from stack.json (idempotent)
if command -v docker &>/dev/null && docker info &>/dev/null; then
    docker mcp catalog pull mcp/docker-mcp-catalog:latest >/dev/null 2>&1 || true
    if ! docker mcp profile show stack >/dev/null 2>&1; then
        docker mcp profile create --name stack --id stack >/dev/null 2>&1
        [ -f "$STACK_DIR/docker-mcp/postgres.yaml" ] && \
            docker mcp profile server add stack \
                --server "file://$STACK_DIR/docker-mcp/postgres.yaml" >/dev/null 2>&1
        echo "  Docker MCP profile 'stack': created (postgres)"
    else
        echo "  Docker MCP profile 'stack': exists"
    fi
else
    echo "  docker: CLI/daemon not available — MCP profile skipped (Docker Desktop cask on a fresh machine, or start the app)"
fi
# Playwright browsers (shared cache, idempotent)
if command -v npx &>/dev/null; then
    npx playwright install chromium >/dev/null 2>&1 && echo "  Playwright chromium: ready" || echo "  Playwright chromium: install skipped (network)"
fi
# libpq (psql) is keg-only — expose to every zsh (agent shells are non-interactive, .zshenv) PATH
LIBPQ_BIN="$(brew --prefix libpq 2>/dev/null)/bin"
if [ -d "$LIBPQ_BIN" ] && ! grep -q "opt/libpq/bin" "$HOME/.zshenv" 2>/dev/null; then
    printf '\n# libpq (psql) — keg-only, exposed by the stack\nexport PATH="%s:$PATH"\n' "$LIBPQ_BIN" >> "$HOME/.zshenv"
    echo "  psql: PATH block added to .zshenv"
else
    echo "  psql: PATH already present"
fi
echo ""

echo ">>> 13/13 Stack check..."
bash "$STACK_DIR/scripts/check-all.sh"

echo ""
echo "============================================"
echo "  Installation complete!"
echo "============================================"
echo ""

# First-start form: if the user filled it in beforehand — apply it right away
if [ -f "$STACK_DIR/first-start.txt" ]; then
    echo ">>> Found a filled first-start form — applying..."
    bash "$STACK_DIR/scripts/apply-first-start.sh" "$STACK_DIR/first-start.txt" || \
        echo "  ⚠️ The form was not applied (incomplete — fix and re-run)"
fi

echo "Remaining setup (first-start form, Craft Apps GUI, Wolfram activation,"
echo "Firecrawl login, project attach) is guided by the AI agent:"
echo ""
echo "  cd \"$STACK_DIR\" && opencode"
echo ""
echo "Start a session here and tell the agent to set up the stack — it walks"
echo "through every step and asks for whatever it needs."
echo "Re-check any time: bash \"$STACK_DIR/scripts/check-all.sh\""
