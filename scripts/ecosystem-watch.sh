#!/bin/bash
# Ecosystem watch: one report for the agent — freshness and expiry of every
# stack component against its official upstream.
# Usage: bash ecosystem-watch.sh   (read-only; never installs anything)
set -uo pipefail

export PATH="/opt/homebrew/opt/libpq/bin:$PATH"

STACK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="$STACK_DIR/stack.json"

if [ ! -f "$MANIFEST" ]; then
    echo "ERROR: $MANIFEST not found"; exit 1
fi

gh_latest() {
    curl -s --max-time 20 "https://api.github.com/repos/$1/releases/latest" \
        | grep -o '"tag_name": "[^"]*"' | cut -d'"' -f4 | sed 's/^v//'
}

npm_latest() {
    curl -s --max-time 20 "https://registry.npmjs.org/$1/latest" | python3 -c "import json,sys; print(json.load(sys.stdin)['version'])" 2>/dev/null
}

semver_lt() { # a < b ?
    [ "$(printf '%s\n' "$1" "$2" | sort -V | head -1)" != "$2" ] && [ "$1" != "$2" ]
}

echo "=== Ecosystem watch ==="
date "+Checked: %Y-%m-%d %H:%M %Z"
echo ""

STALE=0; FAILED=0

row() { # status, component, message
    echo "$1 $2: $3"
}

# ── OpenCode (official brew tap = anomalyco/tap/opencode-v2)
OC_INSTALLED=$(opencode --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)
OC_LATEST=$(brew info --json=v2 anomalyco/tap/opencode-v2 2>/dev/null | python3 -c "import json,sys; d=json.load(sys.stdin); print(d['formulae'][0]['versions']['stable'])" 2>/dev/null)
if [ -n "$OC_INSTALLED" ] && [ -n "$OC_LATEST" ]; then
    if [ "$OC_INSTALLED" = "$OC_LATEST" ]; then
        row "✅" "OpenCode" "$OC_INSTALLED (official tap: current)"
    else
        row "⬆️" "OpenCode" "$OC_INSTALLED → $OC_LATEST — brew upgrade anomalyco/tap/opencode-v2"
        STALE=$((STALE+1))
    fi
else
    row "❓" "OpenCode" "installed: ${OC_INSTALLED:-?}, tap: ${OC_LATEST:-?}"
    FAILED=$((FAILED+1))
fi

# ── brew formulae + casks from the manifest
BREW_PKGS=$(python3 -c "
import json
d=json.load(open('$MANIFEST'))
names=[p for p in d['brew']['formulae']]
names+=[c['name'] for c in d['brew']['casks']]
names+=[c['name'] for c in d['brew'].get('casks_conditional',[])]
print('|'.join(names))")
BREW_OUTDATED=$(brew outdated --verbose 2>/dev/null | grep -E "$BREW_PKGS" || true)
echo "$BREW_PKGS" | tr '|' '\n' | while read -r pkg; do
    if echo "$BREW_OUTDATED" | grep -q "$pkg"; then
        echo "⬆️ brew: $pkg — $(echo "$BREW_OUTDATED" | grep "$pkg" | awk '{print $NF}')"
    else
        echo "✅ brew: $pkg (current)"
    fi
done | sed 's/^/   /'

# ── Craft Apps (official releases: github.com/storytold/<app>)
CRAFT_LIST=$(python3 -c "import json; print(' '.join(json.load(open('$MANIFEST'))['craft_apps']))")
for app in $CRAFT_LIST; do
    CLI="$STACK_DIR/craft-cli/$app-cli"
    APP=$(python3 -c "print('$app'.capitalize())")
    LATEST=$(gh_latest "storytold/$app")
    if [ -x "$CLI" ]; then
        CUR=$("$CLI" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)
        if [ -n "$LATEST" ] && [ "$CUR" != "$LATEST" ]; then
            echo "   ⬆️ $APP CLI: $CUR → $LATEST"
            STALE=$((STALE+1))
        else
            echo "   ✅ $APP CLI: ${CUR:-?}"
        fi
    else
        echo "   ❓ $APP CLI not installed"; FAILED=$((FAILED+1))
    fi
done

# ── Firecrawl CLI (npm, official package)
FC_CUR=$(firecrawl --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)
FC_LATEST=$(npm_latest firecrawl-cli)
if [ -n "$FC_CUR" ] && [ -n "$FC_LATEST" ]; then
    if [ "$FC_CUR" = "$FC_LATEST" ]; then
        row "✅" "Firecrawl CLI" "$FC_CUR (npm: current)"
    else
        row "⬆️" "Firecrawl CLI" "$FC_CUR → $FC_LATEST — npm i -g firecrawl-cli"
        STALE=$((STALE+1))
    fi
else
    row "❓" "Firecrawl CLI" "installed: ${FC_CUR:-?}, npm: ${FC_LATEST:-?}"
    FAILED=$((FAILED+1))
fi

# ── BPMN Kit CLI (npm; the binary reports its own native version, compare the npm package) ──
BK_CUR=$(python3 -c "import json; print(json.load(open('$(npm root -g)/@bpmnkit/cli/package.json'))['version'])" 2>/dev/null)
BK_LATEST=$(curl -s --max-time 20 "https://registry.npmjs.org/@bpmnkit/cli/latest" | python3 -c "import json,sys; print(json.load(sys.stdin)['version'])" 2>/dev/null)
if [ -n "$BK_CUR" ] && [ -n "$BK_LATEST" ]; then
    if [ "$BK_CUR" = "$BK_LATEST" ]; then
        row "✅" "BPMN Kit CLI" "$BK_CUR (npm: current; native binary: $(bpmnkit --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1))"
    else
        row "⬆️" "BPMN Kit CLI" "$BK_CUR → $BK_LATEST — npm i -g @bpmnkit/cli"
        STALE=$((STALE+1))
    fi
else
    row "❓" "BPMN Kit CLI" "installed: ${BK_CUR:-?}, npm: ${BK_LATEST:-?}"
    FAILED=$((FAILED+1))
fi

# ── VSIX extensions (vscode marketplace-less, pinned tags in stack.json) ──
while IFS='|' read -r extname tag repo; do
    WANT_VER=${tag#vscode-v}
    CUR_VER=$(ls ~/".vscode/extensions/" 2>/dev/null | grep "^$extname" | head -1 | sed "s/^$extname-//; s/-.*//")
    if [ -z "$CUR_VER" ]; then
        row "❓" "VSIX: $extname" "not installed (pin: $WANT_VER)"
        FAILED=$((FAILED+1))
    elif [ "$CUR_VER" = "$WANT_VER" ]; then
        row "✅" "VSIX: $extname" "$CUR_VER (pin: current)"
    else
        row "⬆️" "VSIX: $extname" "$CUR_VER → $WANT_VER — update the tag in stack.json, then update-all.sh"
        STALE=$((STALE+1))
    fi
done <<EOF
$(python3 -c "
import json
for e in json.load(open('$STACK_DIR/stack.json'))['vsix_extensions']:
    print(e['name'] + '|' + e['tag'] + '|' + e['repo'])")
EOF

# ── Adopted system tools (not stack-owned; watched, never removed by the stack) ──
DK_CUR=$(docker --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)
if [ -n "$DK_CUR" ]; then
    if docker info >/dev/null 2>&1; then
        row "✅" "Docker (adopted)" "$DK_CUR — daemon running"
    else
        row "⚠️" "Docker (adopted)" "$DK_CUR — daemon not running (docker-mcp unavailable)"
        FAILED=$((FAILED+1))
    fi
else
    row "❓" "Docker (adopted)" "not installed"
fi
JV=$(java -version 2>&1 | head -1 | grep -oE '"[0-9.]+"' | tr -d '"')
row "$([ -n "$JV" ] && echo ✅ || echo ❓)" "Java (adopted)" "${JV:-not installed} — needed by union-financial-aid backend"
MVN_V=$(mvn -version 2>/dev/null | head -1 | grep -oE '3\.[0-9]+\.[0-9]+')
row "$([ -n "$MVN_V" ] && echo ✅ || echo ❓)" "Maven (adopted)" "${MVN_V:-not installed} — brew-tracked"
PG_APP=$([ -d "/Applications/PostgreSQL 18" ] && echo yes)
row "$([ "$PG_APP" = yes ] && echo ✅ || echo ❓)" "PostgreSQL.app (adopted)" "$([ "$PG_APP" = yes ] && echo 'PostgreSQL 18 (pgAdmin 4, human GUI)' || echo 'not installed')"
PSQL_V=$(psql --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+')
if [ -n "$PSQL_V" ]; then
    row "✅" "psql (libpq)" "$PSQL_V (brew libpq: current)"
else
    row "⬆️" "psql (libpq)" "installed but not on PATH — .zshrc PATH block missing (run setup.sh)"
    STALE=$((STALE+1))
fi
PW_LATEST=$(curl -s --max-time 20 "https://registry.npmjs.org/@playwright/mcp/latest" | python3 -c "import json,sys; print(json.load(sys.stdin)['version'])" 2>/dev/null)
PW_CUR=$(python3 -c "import json; print(json.load(open('$(npm root -g)/@playwright/mcp/package.json'))['version'])" 2>/dev/null)
if [ -n "$PW_CUR" ] && [ -n "$PW_LATEST" ]; then
    if [ "$PW_CUR" = "$PW_LATEST" ]; then
        row "✅" "Playwright MCP" "$PW_CUR (npm: current)"
    else
        row "⬆️" "Playwright MCP" "$PW_CUR → $PW_LATEST — npm i -g @playwright/mcp"
        STALE=$((STALE+1))
    fi
else
    row "❓" "Playwright MCP" "installed: ${PW_CUR:-?}, npm: ${PW_LATEST:-?}"
    FAILED=$((FAILED+1))
fi
if [ -d ~/Library/Caches/ms-playwright ] && ls ~/Library/Caches/ms-playwright 2>/dev/null | grep -q chromium-; then
    row "✅" "Playwright chromium" "$(ls ~/Library/Caches/ms-playwright | grep 'chromium-' | head -1)"
else
    row "⬆️" "Playwright chromium" "browsers not installed — npx playwright install chromium"
    STALE=$((STALE+1))
fi

# ── Manim / ManimGL (pypi)
source "$STACK_DIR/manim-env/bin/activate" 2>/dev/null
MN_CUR=$(pip show manim 2>/dev/null | grep '^Version' | awk '{print $2}')
MN_LATEST=$(curl -s --max-time 20 https://pypi.org/pypi/manim/json | python3 -c "import json,sys; print(json.load(sys.stdin)['info']['version'])" 2>/dev/null)
if [ -n "$MN_CUR" ] && [ -n "$MN_LATEST" ]; then
    if [ "$MN_CUR" = "$MN_LATEST" ]; then
        row "✅" "Manim" "$MN_CUR (pypi: current)"
    else
        row "⬆️" "Manim" "$MN_CUR → $MN_LATEST"
        STALE=$((STALE+1))
    fi
else
    row "❓" "Manim" "installed: ${MN_CUR:-?}"
fi
deactivate 2>/dev/null || true

pypi_latest() {
    curl -s --max-time 20 "https://pypi.org/pypi/$1/json" | python3 -c "import json,sys; print(json.load(sys.stdin)['info']['version'])" 2>/dev/null
}
venv_row() { # venv pip path, package, label
    local pipbin=$1 pkg=$2 label=$3 cur latest
    cur=$("$pipbin" show "$pkg" 2>/dev/null | grep '^Version' | awk '{print $2}')
    latest=$(pypi_latest "$pkg")
    if [ -n "$cur" ] && [ -n "$latest" ]; then
        if [ "$cur" = "$latest" ]; then
            row "✅" "$label" "$cur (pypi: current)"
        else
            row "⬆️" "$label" "$cur → $latest"
            STALE=$((STALE+1))
        fi
    else
        row "❓" "$label" "installed: ${cur:-?}"
        FAILED=$((FAILED+1))
    fi
}
venv_row "$STACK_DIR/jupyter-env/bin/pip" jupyterlab "JupyterLab (jupyter-env)"
# mcp is deliberately pinned <2 in the venvs (2.x renamed FastMCP) — report
# the installed version only, a "stale" verdict here would be noise
row "ℹ️" "mcp (paraview-mcp-env, julia-mcp-env)" "$("$STACK_DIR/paraview-mcp-env/bin/pip" show mcp 2>/dev/null | grep '^Version' | awk '{print $2}') pinned <2 by design"

# ── Julia
JL_CUR=$(julia --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
JL_LATEST=$(curl -s --max-time 20 https://julialang-s3.julialang.org/bin/versions.json | python3 -c "
import json,sys
d=json.load(sys.stdin)
vs=[v for v in d if not any(t in v for t in ('rc','alpha','beta','nightly'))]
print(sorted(vs, key=lambda s:[int(x) for x in s.split('.')])[-1])" 2>/dev/null)
if [ -n "$JL_CUR" ] && [ -n "$JL_LATEST" ]; then
    if semver_lt "$JL_CUR" "$JL_LATEST"; then
        row "⬆️" "Julia" "$JL_CUR → $JL_LATEST — juliaup update"
        STALE=$((STALE+1))
    else
        row "✅" "Julia" "$JL_CUR (julialang.org: current)"
    fi
else
    row "❓" "Julia" "installed: ${JL_CUR:-?}"
fi

# ── Skills store vs sources
STANDALONE=$(ls "$STACK_DIR/skills" 2>/dev/null | grep -v shared-references | wc -l | tr -d ' ')
ARIS=$(grep -v '^#' "$STACK_DIR/aris-skills.txt" 2>/dev/null | grep -c .)
row "ℹ️" "Skills" "standalone: $STANDALONE in skills/, ARIS: ${ARIS:-?} in aris-skills.txt (counts are enforced by check-docs.sh)"

# ── Expiry dates
if command -v wolframscript &>/dev/null; then
    WL_DATE=$(wolframscript -code 'Print[$LicenseExpirationDate]' 2>/dev/null | head -1)
    row "ℹ️" "Wolfram license" "expires: $WL_DATE (renew at https://www.wolfram.com/engine/)"
fi
if [ -f ~/.stack-secrets.sh ]; then
    source ~/.stack-secrets.sh 2>/dev/null
    if [ -n "${PROXY_EXPIRES:-}" ]; then
        row "ℹ️" "Proxy" "expires: $PROXY_EXPIRES (renew before it lapses)"
    fi
fi

echo ""
echo "=== Result: $STALE stale, $FAILED failed checks ==="
[ "$STALE" -gt 0 ] && echo "Run: bash $STACK_DIR/scripts/update-all.sh"
exit 0
