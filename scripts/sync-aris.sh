#!/bin/bash
# Sync ARIS skills from the clone into $STACK_DIR/skills-store/
# Skill list: $STACK_DIR/aris-skills.txt (single source of truth)
# Usage:
#   bash sync-aris.sh            # sync only
#   bash sync-aris.sh --update   # git pull the clone + sync

set -uo pipefail

STACK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILLS_DIR="$STACK_DIR/skills-store"
ARIS_REPO="$STACK_DIR/aris-research-repo"
ARIS_LIST="$STACK_DIR/aris-skills.txt"

if [ ! -f "$ARIS_LIST" ]; then
    echo "ERROR: $ARIS_LIST not found"
    exit 1
fi

if [ ! -d "$ARIS_REPO/skills" ]; then
    echo "ERROR: $ARIS_REPO/skills not found (clone not installed)"
    echo "  Run: bash $STACK_DIR/scripts/setup.sh"
    exit 1
fi

# --update: update the clone first
if [ "${1:-}" = "--update" ]; then
    (cd "$ARIS_REPO" && git pull --ff-only 2>/dev/null && echo "  ARIS repo updated" || echo "  ARIS repo: already up to date or pull failed")
fi

mkdir -p "$SKILLS_DIR"

SYNCED=0
MISSING=0

while IFS= read -r skill || [ -n "$skill" ]; do
    # Skip comments and empty lines
    [[ "$skill" =~ ^[[:space:]]*# ]] && continue
    [[ -z "${skill// }" ]] && continue

    skill="${skill// /}"

    if [ -d "$ARIS_REPO/skills/$skill" ]; then
        rsync -a --delete "$ARIS_REPO/skills/$skill/" "$SKILLS_DIR/$skill/" 2>/dev/null
        # Official dormant mode for skills that cannot run in this environment
        # (no GPU / no external MCP): metadata.opencode/autoinvoke: false keeps
        # the skill registered and explicitly loadable by ID, but the model
        # will never pick it from the available list by accident.
        case "$skill" in
            run-experiment|experiment-queue|training-check|ablation-planner)
                python3 - "$SKILLS_DIR/$skill/SKILL.md" << 'PYDORM' 2>/dev/null || true
import sys, re
p = sys.argv[1]
s = open(p).read()
if "opencode/autoinvoke" not in s:
    if s.startswith("---"):
        s = re.sub(r"^---\n", "---\nmetadata:\n  opencode/autoinvoke: false\n", s, count=1)
    else:
        s = "---\nmetadata:\n  opencode/autoinvoke: false\n---\n\n" + s
    open(p, "w").write(s)
    print(f"  {sys.argv[1].rsplit('/', 2)[-2]}: dormant (autoinvoke off)")
PYDORM
                ;;
        esac
        # Local-only deployment: this stack has no external reviewer MCPs
        # (Codex/Oracle/manual). Upstream covers most skills with a note; append
        # one where it is missing so the agent never waits on a dead tool.
        if [ -f "$SKILLS_DIR/$skill/SKILL.md" ] && ! grep -q "REVIEW_UNAVAILABLE\|Local-only\|local-only" "$SKILLS_DIR/$skill/SKILL.md"; then
            cat >> "$SKILLS_DIR/$skill/SKILL.md" << 'NOTE'

> **Local-only deployment note (this stack):** the external reviewer MCPs
> referenced here (Codex, Oracle, manual-review, Zotero/Obsidian) are NOT
> installed. When a referenced tool is unavailable, print
> `REVIEW_UNAVAILABLE` (or skip that source per the skill's own fallback
> rules) and continue with the local subagent reviewer (agent `reviewer` in
> `.opencode/agents/`) — never stall waiting for an external MCP.
NOTE
        fi
        SYNCED=$((SYNCED + 1))
    else
        echo "  $skill: not found in the ARIS repo — skipping"
        MISSING=$((MISSING + 1))
    fi
done < "$ARIS_LIST"

echo "  ARIS skills synced: $SYNCED"
[ "$MISSING" -gt 0 ] && echo "  Not found in the repo: $MISSING (check aris-skills.txt)"
exit 0
