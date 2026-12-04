#!/bin/bash
# Check that the whole stack works
# Run: cd $STACK_DIR && bash check-all.sh

STACK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="$HOME/.juliaup/bin:$PATH"
# libpq is keg-only — resolve its bin via brew (Apple Silicon and Intel differ)
LIBPQ_BIN="$(brew --prefix libpq 2>/dev/null)/bin"
[ -d "$LIBPQ_BIN" ] && export PATH="$LIBPQ_BIN:$PATH"

echo "=== Stack check ==="
echo ""

# Wolfram
echo -n "Wolfram: "
if command -v wolframscript &>/dev/null && wolframscript -version >/dev/null 2>&1; then
    echo "✅ $(wolframscript -version 2>/dev/null)"
else
    echo "❌ not found"
fi

# ParaView
echo -n "ParaView: "
# Highest version wins (ParaView-6.2.0.app vs ParaView.app); helper falls
# back to python3 tuple sort / plain head -1 when sort -V is unavailable (R1)
PV_GLOB="$(ls -d /Applications/ParaView*.app 2>/dev/null)"
source "$STACK_DIR/scripts/lib/common.sh"
PVAPP="$(stack_highest_version_app "$PV_GLOB")"
[ -n "$PVAPP" ] || PVAPP="$(echo "$PV_GLOB" | head -1)"
if [ -n "$PVAPP" ] && [ -x "$PVAPP/Contents/bin/pvpython" ]; then
    PV_VER=$("$PVAPP/Contents/bin/pvpython" --version 2>/dev/null)
    if [ -n "$PV_VER" ]; then
        echo "✅ $PV_VER"
    else
        # pvpython may not support --version — the mere presence of the binary is enough
        echo "✅ $(basename "$PVAPP")"
    fi
else
    echo "❌ not found"
fi

# Julia
echo -n "Julia: "
if command -v julia &>/dev/null; then
    echo "✅ $(julia --version 2>/dev/null)"
else
    echo "❌ not found"
fi

# LaTeX
echo -n "LaTeX: "
if command -v pdflatex &>/dev/null; then
    echo "✅ $(pdflatex --version 2>/dev/null | head -1)"
else
    echo "❌ not found"
fi

# Manim
echo -n "Manim: "
if [ -f $STACK_DIR/manim-env/bin/activate ]; then
    source $STACK_DIR/manim-env/bin/activate 2>/dev/null
    if python3 -c "import manim" >/dev/null 2>&1; then
        MANIM_VER=$(python3 -c "import manim; print(manim.__version__)" 2>/dev/null)
        echo "✅ v$MANIM_VER"
    else
        echo "❌ import error"
    fi
    deactivate 2>/dev/null
else
    echo "❌ venv not found"
fi

# ManimGL
echo -n "ManimGL: "
if [ -f $STACK_DIR/manim-env/bin/activate ]; then
    source $STACK_DIR/manim-env/bin/activate 2>/dev/null
    if python3 -c "import manimlib" >/dev/null 2>&1; then
        echo "✅ OK"
    else
        echo "❌ import error"
    fi
    deactivate 2>/dev/null
else
    echo "❌ venv not found"
fi

# Jupyter
echo -n "Jupyter: "
if [ -f $STACK_DIR/jupyter-env/bin/activate ]; then
    source $STACK_DIR/jupyter-env/bin/activate 2>/dev/null
    if jupyter --version >/dev/null 2>&1; then
        echo "✅ $(jupyter --version 2>/dev/null | head -1)"
    else
        echo "❌ error"
    fi
    deactivate 2>/dev/null
else
    echo "❌ venv not found"
fi

# VS Code: prefer the `code` CLI (works for any install method),
# fall back to the default app location
echo -n "VS Code: "
VSCODE_BIN="$(command -v code 2>/dev/null || echo "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code")"
if [ -x "$VSCODE_BIN" ]; then
    VS_VER=$("$VSCODE_BIN" --version 2>/dev/null | head -1)
    if [ -n "$VS_VER" ]; then
        echo "✅ $VS_VER"
    else
        echo "✅ installed"
    fi
else
    echo "❌ not found"
fi

# Stack VS Code extensions — the list is read from the manifest (single source
# of truth; setup.sh installs exactly this list, so check-all must check it)
echo -n "VS Code ext: "
if command -v code >/dev/null 2>&1; then
    VS_EXTS=$(code --list-extensions 2>/dev/null)
    # python parse from the manifest — grep-parsers drift when the manifest
    # is reformatted (audit A4); setup.sh installs exactly this list
    MANIFEST_EXTS=$(python3 -c "import json; print(' '.join(json.load(open('$STACK_DIR/stack.json'))['vscode_extensions']))" 2>/dev/null)
    MISSING_EXT=""
    TOTAL_EXT=0
    for ext in $MANIFEST_EXTS; do
        TOTAL_EXT=$((TOTAL_EXT + 1))
        echo "$VS_EXTS" | grep -qix "$ext" || MISSING_EXT="$MISSING_EXT $ext"
    done
    if [ -z "$MISSING_EXT" ]; then
        echo "✅ $TOTAL_EXT/$TOTAL_EXT"
    else
        echo "⚠️ missing:$MISSING_EXT"
    fi
else
    echo "❌ code CLI not found"
fi

# OpenCode
echo -n "OpenCode: "
if command -v opencode >/dev/null 2>&1; then
    echo "✅ $(which opencode)"
else
    echo "❌ not found"
fi

# Firecrawl
echo -n "Firecrawl: "
if command -v firecrawl >/dev/null 2>&1; then
    echo "✅ $(firecrawl --version 2>/dev/null)"
else
    echo "❌ not found"
fi

# tldraw CLI
echo -n "tldraw CLI: "
if command -v tldraw >/dev/null 2>&1; then
    echo "✅ $(tldraw --version 2>/dev/null)"
else
    echo "❌ not found"
fi

# BPMN Kit (CLI + MCP server + VS Code ext)
echo -n "BPMN Kit: "
BK_OK=0; BK_ALL=3
command -v bpmnkit >/dev/null 2>&1 && BK_OK=$((BK_OK+1))
MCP_BPMN="$(npm root -g 2>/dev/null)/@bpmnkit/cli/node_modules/.bin/bpmn-mcp"
[ -x "$MCP_BPMN" ] && BK_OK=$((BK_OK+1))
code --list-extensions 2>/dev/null | grep -q "^bpmnkit.bpmnkit$" && BK_OK=$((BK_OK+1))
if [ "$BK_OK" -eq "$BK_ALL" ]; then
    echo "✅ $BK_OK/$BK_ALL (CLI $(bpmnkit --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1), MCP server, VS Code ext)"
else
    echo "❌ $BK_OK/$BK_ALL (CLI/MCP/VS Code ext)"
fi

# System tools: Docker, psql, Playwright
echo -n "Docker: "
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    echo "✅ $(docker --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1) — daemon running"
elif command -v docker >/dev/null 2>&1; then
    echo "⚠️ CLI present, daemon not running"
else
    echo "❌ not found"
fi
echo -n "psql (libpq): "
if command -v psql >/dev/null 2>&1; then
    echo "✅ $(psql --version | grep -oE '[0-9]+\.[0-9]+')"
else
    echo "❌ not found"
fi
echo -n "Playwright: "
if command -v playwright-mcp >/dev/null 2>&1 && compgen -G "$HOME/Library/Caches/ms-playwright/chromium-*" >/dev/null; then
    echo "✅ MCP + chromium browsers"
else
    echo "❌ MCP or browsers missing"
fi
docker mcp profile show stack >/dev/null 2>&1 \
    && echo "Docker MCP profile: ✅ 'stack' (postgres)" \
    || echo "Docker MCP profile: ⚠️ 'stack' missing (run setup.sh; needs Docker Desktop)"

# Craft Apps (ArtCraft office suite)
echo -n "Craft Apps: "
CRAFT_OK=0; CRAFT_ALL=5
for app in WordCraft GridCraft DeckCraft PdfCraft FigCraft; do
    if [ -d "/Applications/$app.app" ]; then CRAFT_OK=$((CRAFT_OK+1)); fi
done
CLI_OK=0
for cli in wordcraft-cli gridcraft-cli deckcraft-cli pdfcraft-cli figcraft-cli; do
    [ -x $STACK_DIR/craft-cli/$cli ] && CLI_OK=$((CLI_OK+1))
done
if [ "$CRAFT_OK" -eq "$CRAFT_ALL" ] && [ "$CLI_OK" -eq "$CRAFT_ALL" ]; then
    echo "✅ 5/5 apps, 5/5 CLI"
else
    echo "⚠️ apps $CRAFT_OK/5, CLI $CLI_OK/5 — GUI: bash $STACK_DIR/scripts/craft-install.sh, CLI already at $STACK_DIR/craft-cli/"
fi

# Skills store
echo -n "Skills store: "
if [ -d $STACK_DIR/skills-store ]; then
    N=$(ls $STACK_DIR/skills-store | wc -l | tr -d ' ')
    GLOBAL=$(ls ~/.config/opencode/skills 2>/dev/null | wc -l | tr -d ' ')
    if [ "$N" -ge 50 ] && [ "$GLOBAL" -eq 0 ]; then
        # tldraw-offline is installed by the tldraw Desktop app on its first
        # launch: on a fresh machine it is absent until then — not an error,
        # but the user should know it will appear later.
        if [ ! -d $STACK_DIR/skills-store/tldraw-offline ]; then
            echo "✅ $N skills (global dirs clean; tldraw-offline will appear after the first tldraw Desktop launch, then bash $STACK_DIR/scripts/consolidate-skills.sh)"
        else
            echo "✅ $N skills (global dirs clean)"
        fi
    elif [ "$N" -lt 50 ]; then
        echo "⚠️ only $N skills — run: bash $STACK_DIR/scripts/consolidate-skills.sh"
    else
        echo "⚠️ $GLOBAL skills in ~/.config/opencode/skills — run: bash $STACK_DIR/scripts/consolidate-skills.sh"
    fi
else
    echo "❌ $STACK_DIR/skills-store not found"
fi

# MCP servers: the modules each server imports must be present and compatible.
# History: mcp 2.x (released 2025-11) renamed FastMCP → old servers break; the
# ParaView app's bundled python lacks _ssl and ships an old typing_extensions;
# the manim server needs the venv's bin on PATH. Catch all of this here.
echo -n "MCP (julia/manim/paraview): "
MCP_OK=0; MCP_TOTAL=0
for env in julia-mcp-env manim-env paraview-mcp-env; do
    MCP_TOTAL=$((MCP_TOTAL+1))
    if [ -d "$STACK_DIR/$env" ] && "$STACK_DIR/$env/bin/python" -c "from mcp.server.fastmcp import FastMCP" >/dev/null 2>&1; then
        MCP_OK=$((MCP_OK+1))
    fi
done
PV_PATCHED=0
[ -f "$STACK_DIR/paraview-mcp/paraview_mcp_server.py" ] \
    && grep -q 'instructions=default_prompt' "$STACK_DIR/paraview-mcp/paraview_mcp_server.py" \
    && [ -f "$STACK_DIR/paraview-mcp/typing_extensions.py" ] && PV_PATCHED=1
if [ "$MCP_OK" -eq "$MCP_TOTAL" ] && [ "$PV_PATCHED" -eq 1 ]; then
    echo "✅ FastMCP importable in $MCP_OK/$MCP_TOTAL venvs; ParaView patched"
else
    echo "❌ FastMCP $MCP_OK/$MCP_TOTAL venvs; ParaView patches: $PV_PATCHED/1 — re-run: bash $STACK_DIR/scripts/setup.sh"
fi

# New layers (serena / memory / trame / github token / policies)
echo -n "Serena (persistent venv + LSP): "
if [ -x "$STACK_DIR/serena-mcp-env/bin/serena" ] \
   && "$STACK_DIR/serena-mcp-env/bin/serena" --help >/dev/null 2>&1; then
    echo "✅ serena in serena-mcp-env (no uvx cold start)"
else
    echo "❌ serena venv missing — run: bash $STACK_DIR/scripts/setup.sh"
fi
echo -n "Memory server (npx): "
node -e "require.resolve && console.log('✅ node present')" >/dev/null 2>&1 && echo "✅ node present" || echo "❌ node missing"
echo -n "Trame bridge venv: "
"$STACK_DIR/paraview-trame-env/bin/python" -c "from trame.app import get_server; from trame.widgets import paraview" >/dev/null 2>&1 && echo "✅ trame importable" || echo "⚠️ trame venv broken — rerun setup"
echo -n "GitHub token (GH_STACK_TOKEN): "
GT=$(grep '^GH_STACK_TOKEN=' "$HOME/.stack-secrets.sh" 2>/dev/null | cut -d'"' -f2)
if [ -n "$GT" ]; then
    CODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 -H "Authorization: Bearer $GT" https://api.github.com/user 2>/dev/null)
    [ "$CODE" = "200" ] && echo "✅ token live (api 200)" || echo "⚠️ token responded $CODE — renew"
else
    echo "ℹ️ no GH_STACK_TOKEN (optional)"
fi
echo -n "Policies (irreversible-destruction hard-deny): "
python3 -c "
import json, sys
c = json.load(open('$HOME/.config/opencode/opencode.jsonc'))
pol = c.get('policies', [])
assert any(p.get('action') == 'shell' and 'repo delete' in p.get('resource', '') for p in pol), 'missing'
print('✅ present')" 2>/dev/null || echo "⚠️ policies missing in ~/.config/opencode/opencode.jsonc — rerun setup or restore"
echo ""
# Attached projects: every registered project must exist, and its generated
# Attached projects: every registered project must exist, and its generated
# OpenCode config must point to THIS stack (otherwise — stack moved/re-cloned,
# or the project was detached and the registry entry is stale).
echo -n "Attached projects: "
PROJ_OK=0; PROJ_TOTAL=0; PROJ_STALE=0
if [ -f "$STACK_DIR/projects.txt" ]; then
    while IFS= read -r line; do
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        [[ -z "${line// }" ]] && continue
        # SC2088: a literal "~" prefix (not a home-dir path) — expansion is handled below
        # shellcheck disable=SC2088
        case "$line" in
            "~") P="$HOME" ;;
            "~/"*) P="$HOME${line#?}" ;;
            *) P="$line" ;;
        esac
        PROJ_TOTAL=$((PROJ_TOTAL+1))
        if [ ! -d "$P" ]; then
            echo ""
            echo "  ⚠️ $line: folder gone — clean the registry: bash $STACK_DIR/scripts/sync-agents.sh --prune"
            PROJ_STALE=$((PROJ_STALE+1))
        elif [ -f "$P/.opencode/opencode.json" ] && grep -qF "$STACK_DIR" "$P/.opencode/opencode.json"; then
            PROJ_OK=$((PROJ_OK+1))
        else
            echo ""
            echo "  ⚠️ $P: config missing or points to another stack location — re-attach: bash $STACK_DIR/scripts/new-project.sh $P"
            PROJ_STALE=$((PROJ_STALE+1))
        fi
    done < "$STACK_DIR/projects.txt"
fi
if [ "$PROJ_TOTAL" -eq 0 ]; then
    echo "none registered — attach one: bash $STACK_DIR/scripts/new-project.sh <path>"
elif [ "$PROJ_STALE" -eq 0 ]; then
    echo "✅ $PROJ_OK/$PROJ_TOTAL point to this stack"
else
    echo "❌ $PROJ_OK/$PROJ_TOTAL point to this stack — fix the ⚠️ rows above"
fi

echo -n "Docs consistency: "
if bash "$STACK_DIR/scripts/check-docs.sh" >/dev/null 2>&1; then
    echo "✅ (details: bash $STACK_DIR/scripts/check-docs.sh)"
else
    echo "❌ — run: bash $STACK_DIR/scripts/check-docs.sh"
fi

echo ""
echo "=== Done ==="
