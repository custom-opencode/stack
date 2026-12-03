#!/bin/bash
# Install (or remove) the global /stack-connect slash-command.
#
# WHY: the stack is project-scoped by design — a session in an UNATTACHED
# folder has no stack knowledge at all. The only global artifact is ONE
# command file with the stack path BAKED IN at generation time: the user
# types `/stack-connect` in any OpenCode session, the agent runs
# new-project.sh on the active folder, and a NEW session there has the full
# layer (13 MCP + skills + AI department). Nothing else leaks globally.
#
# Usage:
#   bash global-bootstrap.sh            # install / refresh the command
#   bash global-bootstrap.sh --remove   # remove it
# Idempotent; re-run after the stack moves (also auto-refreshed by
# sync-agents.sh when the file is present).

set -euo pipefail

STACK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CMD="$HOME/.config/opencode/commands/stack-connect.md"

if [ "${1:-}" = "--remove" ]; then
    rm -f "$CMD"
    echo "🗑️ $CMD removed (stack stays project-scoped)"
    exit 0
fi

mkdir -p "$(dirname "$CMD")"
cat > "$CMD" << EOF
---
description: Connect the current folder to the AI stack (config + department)
---

Connect the ACTIVE directory to the stack. Run exactly:

\`\`\`bash
bash $STACK_DIR/scripts/new-project.sh \$(pwd)
\`\`\`

Then report what was attached (config, agents, commands) and tell the user:
"Отдел подключён. Начни НОВУЮ сессию в этой папке — слой стека и команда
агентов загружаются при старте сессии." Do not try to reload the current
session's config.
EOF
chmod 600 "$CMD"
echo "✅ /stack-connect installed → $CMD"
echo "   Use in ANY OpenCode session: /stack-connect  (then start a new session in that folder)"
