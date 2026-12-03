#!/bin/bash
# Restore the stack personal files from a backup folder made by
# export-personal.sh — for migration to a new machine (mirror of export).
#
# Usage:
#   bash import-personal.sh <backup-folder>
#   # backup folder from export-personal.sh (~/stack-personal-backup-YYYY-MM-DD)
#
# Restores (if present in the backup):
#   projects.txt      → $STACK_DIR/           — project registry
#   first-start.txt   → $STACK_DIR/           — filled first-start form
#   .stack-secrets.sh → ~/.stack-secrets.sh   — personal data (chmod 600)
#   skills/           → ~/skills/             — tldraw-offline helper
#
# After restoring, re-validates the form (apply-first-start.sh is idempotent)
# and reports what will NOT transfer automatically (Wolfram license data,
# playwright browsers, ~/.aris) — see STACK.md "Migrate to a new machine".

set -euo pipefail

STACK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${1:-}"

if [ -z "$SRC" ] || [ ! -d "$SRC" ]; then
    echo "Usage: bash $0 <backup-folder>"
    echo "Backup folder is produced by export-personal.sh on the old machine."
    exit 1
fi

echo "=== Restoring stack personal data ← $SRC ==="

RESTORED=0
restore() {
    local from="$1" to="$2" label="$3"
    if [ -e "$SRC/$from" ]; then
        [ -e "$to" ] && echo "  ⚠️ overwriting existing: $to"
        mkdir -p "$(dirname "$to")"
        cp -R "$SRC/$from" "$to" && echo "  ✅ $label" && RESTORED=$((RESTORED + 1))
    else
        echo "  ℹ️ not in backup: $from"
    fi
}

restore "projects.txt"      "$STACK_DIR/projects.txt"        "project registry"
restore "first-start.txt"   "$STACK_DIR/first-start.txt"     "first-start form"
restore ".stack-secrets.sh" "$HOME/.stack-secrets.sh"        "personal secrets"
restore "skills"            "$HOME/skills"                   "tldraw helper (~/skills)"

# Re-validate the form and (re)write secrets from it — apply-first-start.sh
# is idempotent; it also fixes a chmod or format drift in an old backup.
if [ -f "$STACK_DIR/first-start.txt" ]; then
    if bash "$STACK_DIR/scripts/apply-first-start.sh"; then
        echo "  ✅ form validated → ~/.stack-secrets.sh regenerated"
    else
        echo "  ❌ form invalid — fix $STACK_DIR/first-start.txt and re-run apply-first-start.sh"
        exit 1
    fi
fi
[ -f "$HOME/.stack-secrets.sh" ] && chmod 600 "$HOME/.stack-secrets.sh"

# Degradation diagnostics: expired proxy between export and import is the
# most common migration surprise — say what to do next, not just ❌.
echo ""
echo "=== Degradation check ==="
bash "$STACK_DIR/scripts/proxy.sh" expiry || true

# Old-registry sanity: paths of projects from another machine may not exist
# here — point at the pruning tool instead of silently keeping dead entries.
if [ -f "$STACK_DIR/projects.txt" ]; then
    DEAD=0
    while IFS= read -r p; do
        [ -n "$p" ] || continue
        [ -d "$p" ] || { echo "  ⚠️ registry path missing: $p"; DEAD=1; }
    done < "$STACK_DIR/projects.txt"
    [ "$DEAD" = 1 ] && echo "  → prune dead entries: bash $STACK_DIR/scripts/sync-agents.sh --prune"
fi

echo ""
echo "✅ Done ($RESTORED items restored)"
echo ""
echo "What transfers automatically: registry, form, secrets, ~/skills."
echo "What activates anew on this machine (expected, see STACK.md):"
echo "  - Wolfram license (wolframscript -activate, creds are in the form)"
echo "  - Playwright chromium + pinned Chrome (setup.sh / update-all.sh)"
echo "  - ~/.aris ARIS state (created by the ARIS skills on first use)"
echo ""
echo "Continue the migration (in order):"
echo "  1. [setup.sh not run yet]  bash $STACK_DIR/scripts/setup.sh"
echo "  2. bash $STACK_DIR/scripts/sync-agents.sh --prune"
echo "  3. bash $STACK_DIR/scripts/check-all.sh   # everything must be ✅"
