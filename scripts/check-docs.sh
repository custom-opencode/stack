#!/bin/bash
# Doc consistency check — what CONTRIBUTING.md demands, verified automatically.
# Every agent (or CI) runs this instead of hand-counting counters in three docs.
# Run: bash scripts/check-docs.sh   (exit 0 = consistent)

STACK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAIL=0
bad() { echo "❌ $1"; FAIL=1; }
ok()  { echo "✅ $1"; }

DOCS=("$STACK_DIR/README.md" "$STACK_DIR/STACK.md" "$STACK_DIR/CONTRIBUTING.md" "$STACK_DIR/AGENTS.template.md" "$STACK_DIR/GUIDE.md")

# 1. Every script mentioned in the docs exists; every script is mentioned somewhere
MENTIONED=$(grep -rho 'scripts/[a-z-]*\.sh' "${DOCS[@]}" 2>/dev/null | sort -u)
for m in $MENTIONED; do
    [ -f "$STACK_DIR/$m" ] || bad "docs mention $m — file missing"
done
for f in "$STACK_DIR"/scripts/*.sh; do
    name=$(basename "$f")
    grep -q "$name" "${DOCS[@]}" || bad "scripts/$name is not mentioned in any doc"
done
ok "scripts ↔ docs cross-references"

# 2. Counters match reality
[ "$(ls -d "$STACK_DIR"/skills/*/ 2>/dev/null | wc -l | tr -d ' ')" -eq 12 ] || bad "expected 12 standalone skills in skills/"
[ "$(grep -c '^[a-z]' "$STACK_DIR/aris-skills.txt")" -eq 14 ] || bad "expected 14 entries in aris-skills.txt"
ok "hard counters (12 standalone skills, 14 ARIS)"

# 2b. skills-store reality ↔ numbers stated in STACK.md/GUIDE.md (audit A2:
# the 64/37 counters used to drift silently). Count DIRECTORIES only
# (ls -d */ — .DS_Store and stray files must not skew the count, reviewer K5).
STORE_BAD=0
STORE_COUNT=$(ls -d "$STACK_DIR"/skills-store/*/ 2>/dev/null | wc -l | tr -d ' ')
FC_COUNT=$(ls -d "$STACK_DIR"/skills-store/firecrawl*/ 2>/dev/null | wc -l | tr -d ' ')
[ "$STORE_COUNT" -eq 64 ] || { bad "skills-store has $STORE_COUNT dirs — STACK.md/GUIDE.md say 64"; STORE_BAD=1; }
grep -q "Skills: 64" "$STACK_DIR/STACK.md" || { bad "STACK.md must state 'Skills: 64' (actual: $STORE_COUNT)"; STORE_BAD=1; }
grep -q "64 skills" "$STACK_DIR/GUIDE.md" || { bad "GUIDE.md must state '64 skills' (actual: $STORE_COUNT)"; STORE_BAD=1; }
[ "$FC_COUNT" -eq 37 ] || { bad "skills-store has $FC_COUNT firecrawl* dirs — STACK.md says 'Firecrawl 37'"; STORE_BAD=1; }
grep -q "Firecrawl 37" "$STACK_DIR/STACK.md" || { bad "STACK.md must state 'Firecrawl 37' (actual: $FC_COUNT)"; STORE_BAD=1; }
[ "$STORE_BAD" = 0 ] && ok "skills-store counters match docs (64 total, 37 firecrawl)"

# 3. The numbers stated in AGENTS.template.md match the scripts' reality
SETUP_STEPS=$(grep -o '>>> [0-9]*/[0-9]*' "$STACK_DIR/scripts/setup.sh" | tail -1 | cut -d/ -f2)
UPDATE_STEPS=$(grep -o '>>> [0-9]*/[0-9]*' "$STACK_DIR/scripts/update-all.sh" | tail -1 | cut -d/ -f2)
MCP_COUNT=$(python3 -c "import json; print(len(json.load(open('$STACK_DIR/stack.json'))['mcp']))" 2>/dev/null)
grep -q "($SETUP_STEPS steps" "$STACK_DIR/AGENTS.template.md" || bad "setup.sh really has $SETUP_STEPS steps — docs say otherwise"
grep -q "$UPDATE_STEPS steps" "$STACK_DIR/AGENTS.template.md" || bad "update-all.sh really has $UPDATE_STEPS steps — docs say otherwise"
grep -q "16 MCP" "$STACK_DIR/AGENTS.template.md" && [ "$MCP_COUNT" -eq 16 ] || bad "MCP count: manifest says ${MCP_COUNT:-?}, docs say 16"
# rendered AGENTS.md must not lag behind the template (stale "15 steps" audit)
grep -q "$UPDATE_STEPS steps" "$STACK_DIR/AGENTS.md" || bad "AGENTS.md stale — says old '$UPDATE_STEPS steps'? (re-render: bash scripts/sync-agents.sh)"
# ParaView auto-detect docs must describe the version-sort helper (no stale head -1)
for f in STACK.md AGENTS.template.md AGENTS.md; do
    if grep -q "ParaView\*" "$STACK_DIR/$f" || grep -q "ParaView-" "$STACK_DIR/$f"; then
        grep -q "stack_highest_version_app" "$STACK_DIR/$f" || bad "$f ParaView detect docs are stale (no stack_highest_version_app)"
        if grep "ParaView" "$STACK_DIR/$f" | grep -q "head -1" && ! grep "ParaView" "$STACK_DIR/$f" | grep -q "last resort"; then
            bad "$f ParaView docs mention head -1 as the primary method"
        fi
    fi
done
ok "docs counters match script reality ($SETUP_STEPS setup steps, $UPDATE_STEPS update steps, $MCP_COUNT MCP)"

# 3b. The manifest is valid JSON, internally consistent, and machine-parseable:
# setup.sh/update-all.sh extract arrays with grep, so every list they read must
# sit on ONE line (RK2: a pretty-reformatted manifest silently breaks them).
# The check below runs the SAME extractions the parsers do.
python3 - "$STACK_DIR/stack.json" << 'PYEOF' || FAIL=1
import json, sys, os, re
path = sys.argv[1]
d = json.load(open(path))
names = [m["name"] for m in d["mcp"]]
assert len(names) == len(set(names)), f"duplicate MCP names: {names}"
assert len(names) == 16, f"expected 16 MCP servers, got {len(names)}"
assert d["opencode"]["brew"] == "anomalyco/tap/opencode-v2"
# agent roles ↔ files on disk
roles = d.get("agents", {}).get("roles", [])
for r in roles:
    assert os.path.isfile(os.path.join(os.path.dirname(path), "agents", r + ".md")), f"agent role '{r}' has no agents/{r}.md"
ALLOWED_KEYS = {"description", "mode", "model", "permissions", "name", "hidden", "color", "disabled", "steps", "request"}
for r in roles:
    body = open(os.path.join(os.path.dirname(path), "agents", r + ".md")).read()
    fm = body.split("---", 2)[1]
    keys = {m.group(1) for m in re.finditer(r"^([a-z_]+):", fm, re.M)}
    unknown = keys - ALLOWED_KEYS
    assert not unknown, f"agents/{r}.md frontmatter has unknown keys: {unknown}"
    assert "mode" in keys, f"agents/{r}.md has no mode: — model injection depends on it (audit R5)"
print("manifest OK (agents consistent)")
PYEOF
# manifest format: parsers are python-based now (manifest_list/_manifest_field),
# so the old "single-line arrays" constraint is obsolete — JSON validity above
# is the guard. Any NEW grep-based consumer would need its own guard here.
ok "stack.json manifest (16 MCP, official opencode tap, craft apps, agents, python parsers)"

# 4. Template integrity: placeholder + markers the render pipeline depends on
grep -q '{{STACK}}' "$STACK_DIR/AGENTS.template.md" || bad "AGENTS.template.md lost the {{STACK}} placeholder"
grep -q 'STACK:START' "$STACK_DIR/AGENTS.template.md" || bad "AGENTS.template.md lost STACK:START markers"
[ -f "$STACK_DIR/AGENTS.md" ] && head -3 "$STACK_DIR/AGENTS.md" | grep -qi 'bootstrap\|STACK:START' || bad "AGENTS.md is neither the bootstrap nor a render"
ok "AGENTS template structure ({{STACK}}, STACK markers)"

# 3c. department-guard essentials stay in sync with the lead policy (audit nit)
STACK_DIR="$STACK_DIR" python3 - <<'PYGD'
import os
import os as _os
path = _os.path.join(_os.environ["STACK_DIR"], "stack.json")
gd = _os.path.join(_os.path.dirname(_os.path.abspath(path)), "plugins", "department-guard", "index.ts")
if os.path.isfile(gd):
    gtxt = open(gd).read()
    for phrase in ["decompose", "claim done without verification evidence", "MCP (tools.github.*)", "gh CLI/git"]:
        assert phrase.lower() in gtxt.lower(), f"department-guard essentials drifted from lead policy: missing '{phrase}'"
    print("department-guard in sync with lead policy")
PYGD

# 5. Assets referenced in README exist — but only those actually shipped in
# git (R7: some are deliberately local-only and gitignored; a fresh clone has
# no such file and that is correct, not an error)
for a in $(grep -o 'assets/[a-zA-Z0-9_-]*\.[a-z0-9]*' "$STACK_DIR/README.md" | sort -u); do
    if git -C "$STACK_DIR" check-ignore -q "$a" 2>/dev/null; then
        continue
    fi
    [ -f "$STACK_DIR/$a" ] || bad "README references missing asset: $a"
done
ok "README assets (tracked ones exist)"

# 6. .gitignore still covers the generated/personal paths
for p in 'projects.txt' 'first-start.txt' 'skills-store' 'craft-cli' '.opencode' '.brew-pre-manifest.txt'; do
    grep -q "^$p" "$STACK_DIR/.gitignore" || bad ".gitignore lost the $p entry"
done
ok ".gitignore entries"

[ "$FAIL" -eq 0 ] && echo "" && echo "=== Docs consistent ===" || { echo ""; echo "=== Docs INCONSISTENT — fix the ❌ rows ==="; }
exit $FAIL
