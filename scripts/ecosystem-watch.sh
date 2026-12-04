#!/bin/bash
# Ecosystem watch: one report for the agent — freshness and expiry of every
# stack component against its official upstream.
# Usage: bash ecosystem-watch.sh   (read-only; never installs anything)
set -uo pipefail

# libpq is keg-only — resolve its bin via brew (Apple Silicon and Intel differ)
LIBPQ_BIN="$(brew --prefix libpq 2>/dev/null)/bin"
[ -d "$LIBPQ_BIN" ] && export PATH="$LIBPQ_BIN:$PATH"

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
    # sort -V is not guaranteed on every BSD/macOS sort — same detect/fallback
    # pattern as stack_highest_version_app in lib/common.sh (reviewer C4)
    [ "$1" != "$2" ] || return 1
    if printf '1.9\n1.10\n' | sort -V 2>/dev/null | head -1 | grep -q '^1\.9$'; then
        [ "$(printf '%s\n' "$1" "$2" | sort -V | head -1)" = "$1" ]
    elif command -v python3 >/dev/null 2>&1; then
        python3 - "$1" "$2" <<'PYEOF' | grep -q '^1$'
import re, sys
ver = lambda s: [int(x) for x in re.findall(r"\d+", s)] or [0]
a, b = ver(sys.argv[1]), ver(sys.argv[2])
print(1 if a < b else 0)
PYEOF
    else
        [ "$1" = "$(printf '%s\n' "$1" "$2" | sort | head -1)" ]
    fi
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
# Use process substitution so the while-loop runs in THIS shell (RK5: a pipe
# used to run it in a subshell, silently losing the STALE counter)
while IFS= read -r pkg; do
    [ -n "$pkg" ] || continue
    if echo "$BREW_OUTDATED" | grep -q "$pkg"; then
        echo "   ⬆️ brew: $pkg — $(echo "$BREW_OUTDATED" | grep "$pkg" | awk '{print $NF}')"
        STALE=$((STALE+1))
    else
        echo "   ✅ brew: $pkg (current)"
    fi
done < <(echo "$BREW_PKGS" | tr '|' '\n')

# ── GitHub PAT expiry (GH_STACK_TOKEN_EXPIRES in secrets) — same discipline as proxy ──
GITHUB_EXPIRES=$(grep '^GH_STACK_TOKEN_EXPIRES=' "$HOME/.stack-secrets.sh" 2>/dev/null | cut -d'"' -f2)
if [ -n "$GITHUB_EXPIRES" ]; then
    GEPOCH=$(date -j -f "%Y-%m-%d" "$GITHUB_EXPIRES" +%s 2>/dev/null)
    if [ -n "$GEPOCH" ]; then
        GDAYS=$(( (GEPOCH - $(date +%s)) / 86400 ))
        if [ "$GDAYS" -lt 0 ]; then
            echo "❌ GitHub PAT expired on $GITHUB_EXPIRES — renew (github.com/settings/tokens), update GH_STACK_TOKEN_EXPIRES in the form"
            STALE=$((STALE+1))
        elif [ "$GDAYS" -lt 7 ]; then
            echo "⚠️  GitHub PAT expires in $GDAYS days ($GITHUB_EXPIRES) — renew soon"
        else
            echo "✅ GitHub PAT valid ($GDAYS days left)"
        fi
    else
        echo "⚠️ GH_STACK_TOKEN_EXPIRES unrecognized: '$GITHUB_EXPIRES' (use YYYY-MM-DD)"
    fi
else
    echo "ℹ️ GitHub PAT: no expiry tracked (add GH_STACK_TOKEN_EXPIRES to the form)"
fi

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
while IFS='|' read -r extname tag _repo; do
    WANT_VER=${tag#vscode-v}
    CUR_VER=$(compgen -G "$HOME/.vscode/extensions/$extname-*" 2>/dev/null | head -1 | sed "s|.*/$extname-||; s/-.*//")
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

# ── System tools (stack-owned) ──
DK_CUR=$(docker --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)
DK_OUT=$(brew outdated --cask --verbose docker-desktop 2>/dev/null | head -1 | grep -oE '[0-9.]+[^ )]*' | tail -1)
if [ -n "$DK_CUR" ] && [ -n "$DK_OUT" ]; then
    row "⬆️" "Docker" "$DK_CUR → $DK_OUT available (brew cask) — update-all.sh"
    STALE=$((STALE+1))
elif [ -n "$DK_CUR" ]; then
    if docker info >/dev/null 2>&1; then
        row "✅" "Docker" "$DK_CUR — daemon running (brew cask: current)"
    else
        row "⚠️" "Docker" "$DK_CUR — daemon not running (docker-mcp unavailable)"
        FAILED=$((FAILED+1))
    fi
else
    row "❓" "Docker" "not installed (cask docker-desktop on a fresh machine)"
fi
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
PW_CACHE="$HOME/Library/Caches/ms-playwright"
if compgen -G "$PW_CACHE/chromium-*" >/dev/null; then
    row "✅" "Playwright chromium" "$(compgen -G "$PW_CACHE/chromium-*" | head -1 | sed 's|.*/||')"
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
# serena-mcp-env installs the UNPINNED upstream serena-agent — its mcp 2.x
# comes from the upstream dep, isolated in its own venv (no FastMCP breakage)
row "ℹ️" "mcp (serena-mcp-env)" "$("$STACK_DIR/serena-mcp-env/bin/pip" show mcp 2>/dev/null | grep '^Version' | awk '{print $2}') unpinned by upstream (isolated venv)"

# ── Trame bridge (pypi; the ParaView web-delivery venv) ──
if [ -x "$STACK_DIR/paraview-trame-env/bin/pip" ]; then
    TR_CUR=$("$STACK_DIR/paraview-trame-env/bin/pip" show trame 2>/dev/null | grep '^Version' | awk '{print $2}')
    TR_LATEST=$(curl -s --max-time 20 https://pypi.org/pypi/trame/json | python3 -c "import json,sys; print(json.load(sys.stdin)['info']['version'])" 2>/dev/null)
    if [ -n "$TR_CUR" ] && [ -n "$TR_LATEST" ]; then
        if [ "$TR_CUR" = "$TR_LATEST" ]; then
            row "✅" "Trame" "$TR_CUR (pypi: current)"
        else
            row "⬆️" "Trame" "$TR_CUR → $TR_LATEST"
            STALE=$((STALE+1))
        fi
    fi
fi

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
STANDALONE=$(find "$STACK_DIR/skills" -maxdepth 1 -mindepth 1 -type d -not -name shared-references 2>/dev/null | wc -l | tr -d ' ')
ARIS=$(grep -v '^#' "$STACK_DIR/aris-skills.txt" 2>/dev/null | grep -c .)
row "ℹ️" "Skills" "standalone: $STANDALONE in skills/, ARIS: ${ARIS:-?} in aris-skills.txt (counts are enforced by check-docs.sh)"

# ── Expiry dates
if command -v wolframscript &>/dev/null; then
    WL_DATE=$(wolframscript -code 'Print[$LicenseExpirationDate]' 2>/dev/null | head -1)
    row "ℹ️" "Wolfram license" "expires: $WL_DATE (renew at https://www.wolfram.com/engine/)"
fi
SECRETS_FILE="$HOME/.stack-secrets.sh"
# SC1090: the path is fixed at $HOME/.stack-secrets.sh; secrets are optional
# shellcheck disable=SC1090
if [ -f "$SECRETS_FILE" ]; then
    source "$SECRETS_FILE" 2>/dev/null
    if [ -n "${PROXY_EXPIRES:-}" ]; then
        row "ℹ️" "Proxy" "expires: $PROXY_EXPIRES (renew before it lapses)"
    fi
fi

echo ""
echo "=== Result: $STALE stale, $FAILED failed checks ==="
[ "$STALE" -gt 0 ] && echo "Run: bash $STACK_DIR/scripts/update-all.sh"
[ "$FAILED" -gt 0 ] && exit 1
exit 0
