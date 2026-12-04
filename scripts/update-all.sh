#!/bin/bash
# Full stack update script
# Run: cd $STACK_DIR && bash update-all.sh
# Updates: brew, Apple CLT/system, external repos, tldraw-mcp,
#          Python venvs, npm CLIs, VS Code extensions, ARIS skills,
#          standalone skills, Julia, Wolfram, Craft Apps

set -uo pipefail

# Maintenance monopoly: shared lib (same block used to be copy-pasted in
# 4 scripts — audit 2026-12-04).
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
stack_lock_acquire

STACK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Network: route downloads through the proxy (pip/uv/git/brew read these env
# vars) — mirror of setup.sh's proxy init (reviewer R1: the serena venv
# update needs it; source is set-safe, the secrets file may be absent)
if [ -f "$HOME/.stack-secrets.sh" ]; then
    source "$STACK_DIR/scripts/proxy.sh" || true
    "$STACK_DIR/scripts/proxy.sh" git on >/dev/null 2>&1 || true
fi

manifest_list() { # $1 = dotted key path (e.g. brew.formulae, python.jupyter_env)
    python3 - "$STACK_DIR/stack.json" "$1" <<PYHELP
import json, sys
d = json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."):
    d = d[k]
print(" ".join(v.strip('"') for v in d))
PYHELP
}

ver_newer() { # $1 = installed, $2 = latest → true if $2 > $1
    # Semantic compare split on dots: string inequality is wrong for 1.10 vs 1.9 (audit A6).
    # Non-numeric components are sanitized to their leading digits (reviewer K4)
    [ "$1" = "$2" ] && return 1
    local -a A B
    IFS=. read -ra A <<< "$1"
    IFS=. read -ra B <<< "$2"
    local i a b
    for i in 0 1 2 3; do
        a=${A[i]:-0}; b=${B[i]:-0}
        if [[ "$a" =~ ^[0-9]+ ]]; then a=${BASH_REMATCH[0]}; else a=0; fi
        if [[ "$b" =~ ^[0-9]+ ]]; then b=${BASH_REMATCH[0]}; else b=0; fi
        [ "$a" -eq "$b" ] || return $(( b > a ? 0 : 1 ))
    done
    return 1
}

# ── Task 11: craft CLI mcp contract auto-adaptation ────────────
# New craft CLI releases changed their roots-flag support (wordcraft 0.20.0
# gained --automation-read-root, gridcraft 0.20.0 dropped it) — probe the
# contract after each install/update and adjust the manifest automatically.
craft_mcp_contract_decision() { # $1 = probe output → add|remove|no-op
    # First branch stays case-sensitive (exact CLI error text); the add
    # branch is case-insensitive — upstream wording varies (reviewer nit 1)
    if printf '%s' "$1" | grep -q "unknown option --automation-read-root"; then
        echo "remove"
    elif printf '%s' "$1" | grep -qiE "automation-read-root|requires both|files confined"; then
        echo "add"
    else
        echo "no-op"
    fi
}

craft_mcp_manifest_adjust() { # $1 = repo, $2 = decision (add|remove|no-op)
    # Sidecar (reviewer B1, вариант (а)): machine facts live in the gitignored
    # stack.local.json, the tracked manifest stays a pure declaration — same
    # pattern as .brew-pre-manifest. Merge-in: only the overridden app.
    local repo=$1 decision=$2 sidecar="$STACK_DIR/stack.local.json"
    [ "$decision" = "no-op" ] && return 0
    python3 - "$sidecar" "$repo" "$decision" "$APP_NAME" <<'PY'
import json, os, sys
path, repo, decision, app_name = sys.argv[1:5]
desired = ["__STACK__/craft-cli/" + repo + "-cli", "mcp"]
if decision == "add":
    desired += ["--automation-read-root", "__HOME__", "--automation-write-root", "__HOME__"]
try:
    d = json.load(open(path))
except FileNotFoundError:
    d = {}
d.setdefault("mcp", {})
cur = d["mcp"].get(repo, {})
if cur.get("command") == desired:
    sys.exit(0)               # sidecar already right — nothing to write
cur["command"] = desired
d["mcp"][repo] = cur
tmpf = path + ".tmp"
json.dump(d, open(tmpf, "w"), indent=1, ensure_ascii=False)
open(tmpf, "a").write("\n")
os.replace(tmpf, path)        # atomic, same pattern as gen-opencode-config
print(f"  {app_name}: mcp contract adapted via stack.local.json ({'with' if decision == 'add' else 'without'} roots)")
PY
}

echo "============================================"
echo "  Stack update"
echo "============================================"
echo ""

# ═══════════════════════════════════════
# 1. GIT PULL (the repo itself)
# ═══════════════════════════════════════

echo ">>> 1/16 Repository..."
cd "$STACK_DIR" || exit 1
git pull --ff-only 2>/dev/null && echo "  Repository updated" || echo "  Repository already up to date or error"
echo ""

# ═══════════════════════════════════════
# 2. HOMEBREW (stack packages only)
# ═══════════════════════════════════════

echo ">>> 2/16 Homebrew (stack packages only)..."
brew update
# OpenCode: update the way it was installed (no assumptions about the method):
#   brew-installed → brew upgrade; npm-installed → npm update; otherwise
#   the binary's own `opencode upgrade` covers script/cargo installs.
OC_UPDATE=""
OC_BREW_NAME=""
if brew list --formula anomalyco/tap/opencode-v2 &>/dev/null; then
    OC_UPDATE="brew"; OC_BREW_NAME="anomalyco/tap/opencode-v2"
elif brew list --formula opencode &>/dev/null; then
    OC_UPDATE="brew"; OC_BREW_NAME="opencode"
elif npm ls -g opencode-ai opencode >/dev/null 2>&1; then
    OC_UPDATE="npm"
elif command -v opencode &>/dev/null; then
    OC_UPDATE="self"
fi
BREW_UPGRADE_PKGS=$(manifest_list brew.formulae)
case "$OC_UPDATE" in
    brew) echo "  opencode: updating via brew"; BREW_UPGRADE_PKGS="$BREW_UPGRADE_PKGS $OC_BREW_NAME" ;;
    npm)  npm update -g opencode-ai opencode >/dev/null 2>&1 || echo "  opencode npm update: skipped" ;;
    self) opencode upgrade >/dev/null 2>&1 || echo "  opencode upgrade: skipped/failed (update manually)" ;;
    *)    BREW_UPGRADE_PKGS="$BREW_UPGRADE_PKGS anomalyco/tap/opencode-v2" ;;
esac
brew upgrade $BREW_UPGRADE_PKGS 2>/dev/null || echo "  brew: some packages updated"
brew cleanup --prune=all --quiet 2>/dev/null
echo ""

# ── 3. BREW CASKS (GUI apps) ───────────────────────────────────
# Upgrade the manifest casks via brew — brew is the single version owner
# (AGENTS.md; the user disabled Docker Desktop's own auto-update for exactly
# this). A RUNNING app is skipped with a message instead of being quit: a
# cask upgrade must not kill the user's work silently (no osascript quit).
# Conditional casks: install/update ONLY when the cask owns the install or
# its 'when' condition (CLI missing) holds — never over a manual install.
echo ">>> 3/16 Brew casks (GUI apps)..."
CASK_ROWS=$(python3 - "$STACK_DIR/stack.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))["brew"]
# TAB separator: app_glob may contain spaces ("Visual Studio Code") — a
# space-delimited read would truncate it (reviewer B1)
rows = [f"{c['name']}\t{c['app_glob']}\t0" for c in m.get("casks", [])]
rows += [f"{c['name']}\t{c['app_glob']}\t1" for c in m.get("casks_conditional", [])]
print("\n".join(rows))
PY
)
[ -n "$CASK_ROWS" ] || echo "  ⚠️ cask list empty — manifest 'brew.casks' broken? (reviewer N2)"
while IFS=$'\t' read -r cask appdir cond; do
    [ -n "$cask" ] && [ -n "$appdir" ] || continue
    if ! brew list --cask "$cask" >/dev/null 2>&1; then
        # Not cask-managed: only a conditional cask whose CLI is genuinely
        # missing gets installed (same guard as setup.sh); manual installs untouched
        if [ "$cond" != "1" ]; then echo "  $cask: not cask-managed — skipped"; continue; fi
        cli=$(python3 - "$STACK_DIR/stack.json" "$cask" <<'PY'
import json, re, sys
c = {x["name"]: x for x in json.load(open(sys.argv[1]))["brew"]["casks_conditional"]}[sys.argv[2]]
m = re.search(r"([a-z][a-z-]*) CLI", c.get("when", ""))
print(m.group(1) if m else "")
PY
)
        # fail-closed: an unparseable 'when' must NOT turn into an unconditional
        # install — skip with a warning (reviewer R2)
        if [ "$cond" = "1" ] && [ -z "$cli" ]; then
            echo "  $cask: ⚠️ unparseable 'when' condition — skipped (fix stack.json brew.casks_conditional)"
            continue
        fi
        if [ -n "$cli" ] && command -v "$cli" >/dev/null 2>&1; then
            echo "  $cask: CLI present — skipped (conditional)"
            continue
        fi
        if brew install --cask "$cask" >/dev/null 2>&1; then
            echo "  $cask: ✅ installed (CLI was missing)"
        else
            echo "  $cask: ⚠️ install failed (check manually)"
        fi
        continue
    fi
    # Cask-managed: running app → skip (never kill the user's work silently)
    if pgrep -f "/Applications/$appdir" >/dev/null 2>&1; then
        echo "  $cask: running — update skipped (close the app and re-run update-all.sh)"
        continue
    fi
    if brew upgrade --cask "$cask" >/dev/null 2>&1; then
        echo "  $cask: ✅"
    else
        echo "  $cask: ⚠️ upgrade failed (check manually)"
    fi
done <<< "$CASK_ROWS"
echo ""
echo ">>> 4/16 Apple (Command Line Tools, system updates)..."
# 3. APPLE (Command Line Tools)
# CLT is updated via softwareupdate (not via brew). An outdated CLT
# breaks building brew formulae from source (see the pkgconf incident).
CLT_PATH=$(xcode-select -p 2>/dev/null)
if [ -n "$CLT_PATH" ] && [ "$CLT_PATH" != "xcode-select: error: unable to get active developer directory..." ]; then
    CLT_VER=$(pkgutil --pkg-info=com.apple.pkg.CLTools_Executables 2>/dev/null | awk '/version:/ {print $2}')
    echo "  CLT: ${CLT_VER:-version unknown} ($CLT_PATH)"
else
    echo "  ⚠️ CLT not active — xcode-select --install"
fi
SU_LIST=$(softwareupdate --list 2>/dev/null)
CLT_LABEL=$(printf '%s' "$SU_LIST" | sed -n 's/.*Label: \(.*Command Line Tools[^,]*\).*/\1/p' | head -1)
if [ -n "$CLT_LABEL" ]; then
    echo "  CLT update available: $CLT_LABEL"
    if sudo -n true 2>/dev/null; then
        softwareupdate -i "$CLT_LABEL" --quiet 2>/dev/null && echo "  ✅ CLT updated" || echo "  ❌ CLT install failed — update manually"
    else
        echo "  ⚠️ sudo required — run manually: sudo softwareupdate -i \"$CLT_LABEL\""
    fi
else
    echo "  CLT: no updates"
fi
if printf '%s' "$SU_LIST" | grep -q "Label" && [ -z "$CLT_LABEL" ]; then
    echo "  ⚠️ macOS updates available — install in System Settings → Software Update"
fi
echo ""

# ═══════════════════════════════════════
# 4. EXTERNAL MCP REPOS
# ═══════════════════════════════════════

echo ">>> 5/16 External MCP repositories..."
for repo in paraview-mcp manim-mcp julia-mcp tldraw-mcp WolframLanguageForJupyter; do
    if [ -d "$STACK_DIR/$repo" ]; then
        (cd "$STACK_DIR/$repo" && git pull --ff-only 2>/dev/null && echo "  $repo: updated" || echo "  $repo: up to date or error")
    else
        echo "  $repo: not found, skipping"
    fi
done
echo ""

# ═══════════════════════════════════════
# 5. TLDRAW MCP BUILD
# ═══════════════════════════════════════

echo ">>> 6/16 tldraw MCP build..."
if [ -d "$STACK_DIR/tldraw-mcp" ]; then
    cd "$STACK_DIR/tldraw-mcp" || exit 1
    npm install --silent || echo "  npm install: error (check the network)"
    npm run build --silent || echo "  npm build: error"
    echo "  tldraw-mcp built"
else
    echo "  tldraw-mcp: not found, skipping"
fi
echo ""

# ═══════════════════════════════════════
# 6. PYTHON VENVS (5)
# ═══════════════════════════════════════

echo ">>> 7/16 Python venv..."

update_venv() {
    local name=$1; shift
    local dir="$STACK_DIR/$name"
    if [ ! -d "$dir" ]; then
        echo "  $name: not found, skipping"
        return
    fi
    source "$dir/bin/activate"
    pip install --upgrade --quiet "$@" 2>/dev/null
    deactivate
    echo "  $name: updated"
}

update_venv manim-env $(manifest_list python.manim_env)
update_venv jupyter-env $(manifest_list python.jupyter_env)

# Serena MCP venv: re-resolve latest from git (dev build, no version pin).
# Not via update_venv's activate+pip — the install needs uv (same as setup.sh);
# proxy env comes from the proxy init right after the lock acquire (reviewer R1).
if [ -x "$STACK_DIR/serena-mcp-env/bin/serena" ]; then
    if uv pip install --upgrade --python "$STACK_DIR/serena-mcp-env/bin/python" "$(manifest_list python.serena_env)" >/dev/null 2>&1; then
        echo "  serena-mcp-env: updated"
    else
        echo "  serena-mcp-env: ⚠️ update failed (proxy/network?)"
    fi
else
    echo "  serena-mcp-env: not found, skipping"
fi

# ParaView MCP venv
if [ -d "$STACK_DIR/paraview-mcp-env" ]; then
    source "$STACK_DIR/paraview-mcp-env/bin/activate"
    pip install --upgrade --quiet -r "$STACK_DIR/paraview-mcp/requirements.txt" 2>/dev/null \
        || echo "  ⚠️ requirements.txt missing/failed (upstream changed?) — re-clone paraview-mcp"
    pip install --quiet $(manifest_list python.paraview_mcp_env) 2>/dev/null
    deactivate
    # Re-apply ParaView MCP patches (git pull restores upstream code)
    sed -i '' 's/FastMCP("ParaView", system_prompt=default_prompt)/FastMCP("ParaView", instructions=default_prompt)/' \
        "$STACK_DIR/paraview-mcp/paraview_mcp_server.py" 2>/dev/null || true
    if grep -q 'system_prompt=default_prompt' "$STACK_DIR/paraview-mcp/paraview_mcp_server.py" 2>/dev/null; then
        echo "  ⚠️ ParaView MCP patch not applied (upstream signature changed) — check paraview_mcp_server.py"
    fi
    PV_SITES="$("$STACK_DIR/paraview-mcp-env/bin/python" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])' 2>/dev/null)"
    # fallback via glob, not a pinned 3.12 literal (reviewer D3)
    PV_SITES_FB="$(ls -d "$STACK_DIR/paraview-mcp-env"/lib/python3.*/site-packages 2>/dev/null | head -1)"
    cp "${PV_SITES:-$PV_SITES_FB}/typing_extensions.py" \
        "$STACK_DIR/paraview-mcp/typing_extensions.py" 2>/dev/null || true
    echo "  paraview-mcp-env: updated (patches applied)"
else
    echo "  paraview-mcp-env: not found, skipping"
fi

# Julia MCP venv
if [ -d "$STACK_DIR/julia-mcp-env" ]; then
    source "$STACK_DIR/julia-mcp-env/bin/activate"
    # the <2 pin is mandatory: mcp 2.x renamed FastMCP and breaks the server
    pip install --upgrade --quiet $(manifest_list python.julia_mcp_env) 2>/dev/null
    deactivate
    echo "  julia-mcp-env: updated"
else
    echo "  julia-mcp-env: not found, skipping"
fi
if [ -d "$STACK_DIR/paraview-trame-env" ]; then
    TRAME_PKGS=$(python3 -c "import json; print(' '.join(json.load(open('$STACK_DIR/stack.json'))['python']['paraview_trame_env']))" 2>/dev/null)
    "$STACK_DIR/paraview-trame-env/bin/pip" install --upgrade --quiet $TRAME_PKGS 2>/dev/null \
        && echo "  paraview-trame-env: updated" || echo "  paraview-trame-env: ⚠️ update failed"
else
    echo "  paraview-trame-env: not found, skipping"
fi
echo ""

# ═══════════════════════════════════════
# 7. NPM GLOBAL CLI
# ═══════════════════════════════════════

echo ">>> 8/16 npm global CLI..."
NPM_GLOBALS="$(manifest_list npm.global) $(STACK_JSON="$STACK_DIR/stack.json" python3 -c 'import json, os; print(json.load(open(os.environ["STACK_JSON"]))["npm"]["tldraw_cli"])')"
NPM_GLOBALS=$(echo "$NPM_GLOBALS" | tr ' ' '\n' | grep . | sed 's/$/@latest/' | paste -sd ' ' -)
cd "$STACK_DIR" && npm install -g --allow-scripts=puppeteer $NPM_GLOBALS || echo "  npm: partial update (sudo may be needed, or check the network)"
echo "  firecrawl-cli: $(firecrawl --version 2>/dev/null || echo 'not installed')"
echo "  tldraw CLI: $(tldraw --version 2>/dev/null || echo 'not installed')"
echo "  bpmnkit CLI: $(bpmnkit --version 2>/dev/null || echo 'not installed')"

# VSIX extensions (not on a marketplace): compare with the pinned tag in
# stack.json, install the new .vsix from GitHub Releases when it moves.
if command -v code &>/dev/null && python3 -c "import json; assert json.load(open('$STACK_DIR/stack.json'))['vsix_extensions']" 2>/dev/null; then
    [ -f "$HOME/.stack-secrets.sh" ] && source "$HOME/.stack-secrets.sh" >/dev/null 2>&1 && \
        export http_proxy HTTP_PROXY https_proxy HTTPS_PROXY all_proxy 2>/dev/null
    python3 -c "
import json
for e in json.load(open('$STACK_DIR/stack.json'))['vsix_extensions']:
    print(e['tag'] + '|' + e['asset'] + '|' + e['name'] + '|' + e['repo'])" | while IFS='|' read -r tag asset extname repo; do
        WANT_VER=${tag#vscode-v}
        if code --list-extensions 2>/dev/null | grep -q "^$extname$"; then
            CUR_VER=$(compgen -G "$HOME/.vscode/extensions/$extname-*" 2>/dev/null | head -1 | sed "s|.*/$extname-||; s/-.*//")
            if [ "$CUR_VER" = "$WANT_VER" ]; then
                echo "  $extname: $CUR_VER up to date"
            else
                echo "  $extname: $CUR_VER → $WANT_VER available — updating from $tag..."
                TMPVSIX=$(mktemp -d)/$asset
                curl -sL --max-time 180 -o "$TMPVSIX" "https://github.com/$repo/releases/download/$tag/$asset" \
                    && code --install-extension "$TMPVSIX" --force >/dev/null 2>&1 \
                    && echo "  $extname: ✅ updated" \
                    || echo "  $extname: ⚠️ update failed"
            fi
        else
            echo "  $extname: not installed (run setup.sh)"
        fi
    done
fi

# Firecrawl: update skills (core + build + workflows) from the fresh CLI.
# Installed into temporary global directories — consolidate-skills.sh (step 8)
# moves them into $STACK_DIR/skills-store and cleans the global directories.
echo "  Firecrawl skills..."
firecrawl setup skills >/dev/null 2>&1 || true
firecrawl setup build >/dev/null 2>&1 || true
firecrawl setup workflows >/dev/null 2>&1 || true

# Playwright browsers — follow the npm CLI version (idempotent, shared cache)
npx playwright install chromium >/dev/null 2>&1 && echo "  Playwright chromium: ready" || echo "  Playwright chromium: install skipped"

# Chrome for tldraw export — version comes from the pin of the installed tldraw-cli
CHROME_VER=$(bash "$STACK_DIR/scripts/chrome-version.sh" 2>/dev/null)
if [ -n "$CHROME_VER" ]; then
    if compgen -G "$HOME/.cache/puppeteer/chrome/*$CHROME_VER*" >/dev/null; then
        echo "  Chrome $CHROME_VER: already installed"
    else
        echo "  Chrome $CHROME_VER: installing for tldraw export..."
        npx -y puppeteer browsers install "chrome@$CHROME_VER" 2>/dev/null || echo "  Chrome: install skipped"
    fi
else
    echo "  Chrome: tldraw-cli not found, skipping"
fi
echo ""

# ═══════════════════════════════════════
# 8. VS CODE EXTENSIONS
# ═══════════════════════════════════════

echo ">>> 9/16 VS Code extensions..."
if command -v code >/dev/null 2>&1; then
    code --update-extensions >/dev/null 2>&1 && echo "  Extensions: updated" || echo "  Extensions: update skipped"
    echo "  VS Code updates itself automatically (self-update)"
else
    echo "  code CLI not found, skipping"
fi
echo ""

# ═══════════════════════════════════════
# 9. ARIS SKILLS (list from aris-skills.txt)
# ═══════════════════════════════════════

echo ">>> 10/16 ARIS skills..."
if [ -d "$STACK_DIR/aris-research-repo" ]; then
    bash "$STACK_DIR/scripts/sync-aris.sh" --update || echo "  ARIS: sync skipped"
else
    echo "  ARIS: clone not found, skipping"
fi
echo ""

# ═══════════════════════════════════════
# 10. STANDALONE SKILLS
# ═══════════════════════════════════════

echo ">>> 11/16 Skills (assemble into $STACK_DIR/skills-store)..."
bash "$STACK_DIR/scripts/consolidate-skills.sh" || echo "  Consolidation: skipped"
echo ""

# ═══════════════════════════════════════
# 11. JULIA (environment migration + IJulia)
# ═══════════════════════════════════════

echo ">>> 12/16 Julia..."

# Remember the current environment
OLD_ENV=""
for d in ~/.julia/environments/v*; do
    [ -d "$d" ] && OLD_ENV="$d"
done

juliaup update 2>/dev/null

# Determine the new Julia version
JULIA_VER=$(julia -e 'println(VERSION.major, ".", VERSION.minor)' 2>/dev/null)
[ -n "$JULIA_VER" ] || JULIA_VER=$(juliaup default 2>/dev/null | grep -o '[0-9]\+\.[0-9]\+' | head -1)
NEW_ENV="$HOME/.julia/environments/v$JULIA_VER"

# Ensure the new environment exists: after juliaup update the
# v$JULIA_VER directory is not yet created — without this the migration
# would be silently skipped.
mkdir -p "$NEW_ENV"
if [ ! -f "$NEW_ENV/Project.toml" ]; then
    printf '\n' > "$NEW_ENV/Project.toml"   # empty manifest (no [deps] section)
fi

# If the environment is new (empty) — migrate packages from the old one
if [ -d "$NEW_ENV" ] && [ -n "$OLD_ENV" ] && [ "$OLD_ENV" != "$NEW_ENV" ]; then
    if grep -q "^\[" "$NEW_ENV/Project.toml" 2>/dev/null; then
        echo "  Julia v$JULIA_VER environment already contains packages"
    elif grep -q "^\[" "$OLD_ENV/Project.toml" 2>/dev/null; then
        echo "  Migrating packages: $(basename "$OLD_ENV") → $(basename "$NEW_ENV")"
        # Extract package names from the [deps] section and build a Julia array
        PACKAGES_JL=$(python3 - "$OLD_ENV/Project.toml" << 'PYEOF'
import sys
with open(sys.argv[1]) as f:
    content = f.read()
packages = []
in_deps = False
for line in content.split('\n'):
    line = line.strip()
    if line.startswith('['):
        in_deps = line == '[deps]'
        continue
    if in_deps and '=' in line:
        name = line.split('=')[0].strip().strip('"')
        if name:
            packages.append(name)
print('[' + ', '.join('"' + p + '"' for p in packages) + ']')
PYEOF
)
        if [ -n "$PACKAGES_JL" ] && [ "$PACKAGES_JL" != "[]" ]; then
            echo "  Migrating: $PACKAGES_JL"
            julia -e "using Pkg; Pkg.add($PACKAGES_JL)" 2>/dev/null || echo "  Migration: skipped (error)"
        fi
    fi
fi

# Update packages in the current environment
julia -e 'using Pkg; Pkg.update()' 2>/dev/null || echo "  Julia packages: update skipped"

# Check and build IJulia if needed
julia -e '
try
    using IJulia
    println("  IJulia: OK")
catch
    println("  IJulia: building and registering kernel...")
    using Pkg
    Pkg.build("IJulia")
    using IJulia
    installkernel("Julia $(Base.VERSION.major).$(Base.VERSION.minor)")
    println("  IJulia kernel installed")
end
' 2>/dev/null || echo "  IJulia: skipped"
echo ""

# ═══════════════════════════════════════
# 12. WOLFRAM
# ═══════════════════════════════════════

echo ">>> 13/16 Wolfram..."
WOLFRAM_VER=$(wolframscript -code 'p = PacletInstall["Wolfram/AgentTools"]; Print[p["Version"]]' 2>/dev/null | head -1)
if [ -n "$WOLFRAM_VER" ]; then
    echo "  AgentTools: $WOLFRAM_VER"
    WLIC=$(wolframscript -code 'Print[DateString[$LicenseExpirationDate, {"Year","-","Month","-","Day"}]]' 2>/dev/null | grep -oE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$')
    WYEAR=${WLIC%%-*}; WMONTH=${WLIC#*-}; WMONTH=${WMONTH%%-*}; WDAY=${WLIC#*-}; WDAY=${WDAY#*-}
    if [ -n "$WYEAR" ] && [ -n "$WMONTH" ] && [ -n "$WDAY" ]; then
        WEXP=$(date -j -f "%Y-%m-%d" "$WYEAR-$(printf '%02d' $WMONTH)-$(printf '%02d' $WDAY)" +%s 2>/dev/null)
        if [ -n "$WEXP" ]; then
            WDAYS=$(( ($WEXP - $(date +%s)) / 86400 ))
            if [ "$WDAYS" -lt 0 ]; then
                echo "  ⚠️ Wolfram license EXPIRED — the MCP will not connect! Renew: https://www.wolfram.com/engine/ and run wolframscript -activate"
            elif [ "$WDAYS" -lt 14 ]; then
                echo "  ⚠️ Wolfram license: $WDAYS days — renew: https://www.wolfram.com/engine/"
            else
                echo "  Wolfram license: $WDAYS days"
            fi
        fi
    fi
else
    echo "  Wolfram: update skipped (check the license)"
fi
echo ""

# Craft Apps: compare the installed version with the latest GitHub release.
# Outdated GUI apps are updated via craft-install.sh; headless CLI is updated here.
echo "  Craft Apps..."
CRAFT_GUI_OUTDATED=0
for repo in $(manifest_list craft_apps); do
    APP_NAME=""
    case "$repo" in
        wordcraft) APP_NAME="WordCraft" ;;
        gridcraft) APP_NAME="GridCraft" ;;
        deckcraft) APP_NAME="DeckCraft" ;;
        pdfcraft)  APP_NAME="PdfCraft" ;;
        figcraft)  APP_NAME="FigCraft" ;;
    esac
    [ -z "$APP_NAME" ] && APP_NAME="$repo"
    INSTALLED=""
    [ -d "/Applications/$APP_NAME.app" ] && \
        INSTALLED=$(defaults read "/Applications/$APP_NAME.app/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null)
    LATEST=$(curl -s --max-time 20 "https://api.github.com/repos/storytold/$repo/releases/latest" \
        | grep -o '"tag_name": "[^"]*"' | cut -d'"' -f4 | sed 's/^v//')
    if [ -z "$INSTALLED" ]; then
        echo "  $APP_NAME: not installed (install: bash $STACK_DIR/scripts/craft-install.sh)"
    elif [ -n "$LATEST" ] && ver_newer "$INSTALLED" "$LATEST"; then
        echo "  $APP_NAME: $INSTALLED → $LATEST available — updating GUI via craft-install.sh"
        CRAFT_GUI_OUTDATED=1
    else
        echo "  $APP_NAME: $INSTALLED up to date"
    fi
    # Headless CLI: sync with the fresh release (installs/updates when
    # it differs from $LATEST)
    CLIBIN="$STACK_DIR/craft-cli/$repo-cli"
    CLIVER="$LATEST"  # offline (GitHub API failed) → skip; setup.sh fallback versions are for fresh installs only
    NEED_CLI=0
    [ ! -x "$CLIBIN" ] && NEED_CLI=1
    if [ -x "$CLIBIN" ] && [ -n "$CLIVER" ]; then
        CURCLI=$("$CLIBIN" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
        [ "$CURCLI" != "$CLIVER" ] && NEED_CLI=1
    fi
    if [ "$NEED_CLI" = "1" ] && [ -n "$CLIVER" ]; then
        # Asset name from the release itself (survives artifact renames),
        # template name only as fallback
        ASSET=$(curl -s --max-time 20 "https://api.github.com/repos/storytold/$repo/releases/latest" \
            | grep -o '"name": "[^"]*"' | cut -d'"' -f4 | grep -iE "$repo-cli.*macos.*\.zip$" | head -1)
        [ -z "$ASSET" ] && ASSET="$repo-cli-$CLIVER-macos-universal.zip"
        TMPZIP="/tmp/$repo-cli-$CLIVER.zip"
        if curl -sfL --max-time 600 -o "$TMPZIP" \
            "https://github.com/storytold/$repo/releases/download/v$CLIVER/$ASSET"; then
            rm -rf "$STACK_DIR/craft-cli/${ASSET%.zip}"
            unzip -q -o "$TMPZIP" -d "$STACK_DIR/craft-cli/" \
                && ln -sfn "${ASSET%.zip}/$repo-cli" "$CLIBIN" \
                && chmod +x "$STACK_DIR/craft-cli/${ASSET%.zip}/$repo-cli" \
                && echo "  $APP_NAME CLI: installed/updated to $CLIVER"
            rm -f "$TMPZIP"
            # Task 11: a fresh CLI may support different roots flags than the
            # manifest assumes — probe it (timeout 3, closed stdin so a stdio
            # server exits) and record the override in the gitignored
            # stack.local.json sidecar. Craft phase runs BEFORE step 15
            # (sync-agents regenerates configs manifest+sidecar), so no extra
            # gen-config call is needed here.
            if command -v timeout >/dev/null 2>&1; then
                PROBE_OUT="$(timeout 3 "$CLIBIN" mcp </dev/null 2>&1 | head -20 || true)"
                craft_mcp_manifest_adjust "$repo" "$(craft_mcp_contract_decision "$PROBE_OUT")"
            else
                echo "  ⚠️ no timeout(1) — craft contract probe skipped (brew install coreutils)"
            fi
        else
            echo "  $APP_NAME CLI: download failed"
        fi
    fi
done
# GUI updates: run craft-install.sh once if any app is outdated (it
# re-checks each app and only downloads what is missing)
if [ "$CRAFT_GUI_OUTDATED" = "1" ]; then
    echo "  GUI apps outdated — running craft-install.sh..."
    bash "$STACK_DIR/scripts/craft-install.sh" || echo "  ⚠️ craft-install.sh failed — run it manually"
else
    echo "  GUI apps: up to date"
fi
# ── Firecrawl: account credits (refresh monthly) ──
echo "  Firecrawl credits..."
FC=$(firecrawl credits 2>/dev/null | grep -m1 "Remaining Credits" | grep -o "[0-9,]\+" | tr -d ',')
if [ -n "$FC" ]; then
    echo "  Firecrawl: $FC credits left"
    [ "$FC" -lt 100 ] 2>/dev/null && echo "  ⚠️ credits running out — without login only the free tier works"
else
    echo "  Firecrawl credits: could not get (not logged in?)"
fi

# ── proxy subscription expiry ──
echo "  Proxy..."
bash "$STACK_DIR/scripts/proxy.sh" expiry 2>/dev/null || echo "  ⚠️ proxy check failed"
echo ""

# ═══════════════════════════════════════
# 13. CHECK
# ═══════════════════════════════════════

echo ">>> 14/16 Stack check..."
bash "$STACK_DIR/scripts/check-all.sh"

# ═══════════════════════════════════════
# 14. AGENTS.md SYNC
# ═══════════════════════════════════════

echo ""
echo ">>> 15/16 AGENTS.md sync..."
bash "$STACK_DIR/scripts/sync-agents.sh" --no-hint

# ═══════════════════════════════════════
# 15. FINAL
# ═══════════════════════════════════════

echo ""
echo ">>> 16/16 Final..."
echo "============================================"
echo "  Update complete!"
echo "============================================"
echo ""
echo "⚠️  Restart OpenCode to apply the changes:"
echo "  1. Close all open OpenCode sessions"
echo "  2. Start again: cd ~/project && opencode"
echo ""
