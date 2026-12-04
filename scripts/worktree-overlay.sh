#!/bin/bash
# Create (or reuse) a git worktree and overlay the stack layer into it.
#
# Why: a fresh worktree has the committed AGENTS.md but NOT .opencode/ (it is
# generated and gitignored) — a child session there would silently lose the
# department tools (MCP, skills, agents). This wrapper makes the overlay one
# command instead of a manual step the lead can forget.
#
# Usage (run from ANY folder of the project repo):
#   bash <stack>/scripts/worktree-overlay.sh <path> [base-ref]
#   <path>     — where to create the worktree (e.g. .worktrees/feature-x)
#   [base-ref] — optional branch/tag/commit (default: current HEAD)
# Re-running on an existing worktree dir just refreshes the overlay (idempotent).

set -euo pipefail

STACK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WT="${1:-}"
BASE="${2:-HEAD}"

if [ -z "$WT" ]; then
    echo "Usage: bash $0 <worktree-path> [base-ref]"
    exit 1
fi

if [ ! -d "$WT/.git" ]; then
    git worktree prune   # audit B5: a hand-rm'd worktree leaves a stale registration that kills `add`
    git worktree add "$WT" "$BASE"
    echo "  ✅ worktree created: $WT (base: $BASE)"
else
    echo "  ℹ️ existing worktree: $WT — refreshing the overlay only"
fi
# AGENTS.md is NOT committed in all repos — overlay it if missing (audit B5)
if [ ! -f "$WT/AGENTS.md" ] && [ -f "$STACK_DIR/AGENTS.template.md" ]; then
    sed "s|{{STACK}}|$STACK_DIR|g" "$STACK_DIR/AGENTS.template.md" > "$WT/AGENTS.md"
    echo "  ✅ AGENTS.md rendered into worktree"
fi

bash "$STACK_DIR/scripts/gen-opencode-config.sh" "$WT"
echo "  ✅ stack layer overlaid → $WT/.opencode/"
