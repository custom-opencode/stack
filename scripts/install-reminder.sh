#!/bin/bash
# Install (or remove) a weekly launchd reminder that runs ecosystem-watch.sh
# (READ-ONLY — it never installs anything) and posts a macOS notification when
# the report contains ⬆️/❌/⚠️ rows. Philosophy-compliant: a reminder, not a daemon.
#
# Usage:
#   bash install-reminder.sh             # install the weekly reminder
#   bash install-reminder.sh --remove    # remove it
#   bash install-reminder.sh --run-once  # internal: one watch+notify pass (launchd)
set -euo pipefail
STACK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLIST="$HOME/Library/LaunchAgents/com.stack.ecosystem-watch.plist"

case "${1:-}" in
--remove)
    launchctl bootout "gui/$(id -u)/com.stack.ecosystem-watch" 2>/dev/null || true
    rm -f "$PLIST"
    echo "🗑️ weekly reminder removed"
    exit 0
    ;;
--run-once)
    LOG="$HOME/.local/share/stack/ecosystem-watch.log"
    mkdir -p "$(dirname "$LOG")"
    bash "$STACK_DIR/scripts/ecosystem-watch.sh" > "$LOG" 2>&1 || true
    BAD=$(grep -cE '⬆️|❌|⚠️' "$LOG" || true)
    if [ "$BAD" -gt 0 ]; then
        FIRST=$(grep -E '⬆️|❌|⚠️' "$LOG" | head -1 | tr -d '"')
        osascript -e "display notification \"Problems: $BAD (e.g. ${FIRST:0:80})\" with title \"Stack ecosystem-watch\" sound name \"Glass\"" 2>/dev/null || true
    fi
    exit 0
    ;;
esac

mkdir -p "$HOME/Library/LaunchAgents" "$HOME/.local/share/stack"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.stack.ecosystem-watch</string>
  <key>ProgramArguments</key><array>
    <string>/bin/bash</string>
    <string>$STACK_DIR/scripts/install-reminder.sh</string>
    <string>--run-once</string>
  </array>
  <key>StartCalendarInterval</key>
  <dict><key>Weekday</key><integer>1</integer><key>Hour</key><integer>10</integer></dict>
  <key>StandardOutPath</key><string>$HOME/.local/share/stack/ecosystem-watch.log</string>
</dict></plist>
EOF
launchctl bootstrap "gui/$(id -u)" "$PLIST" && echo "✅ weekly reminder installed (Mondays 10:00; log: ~/.local/share/stack/ecosystem-watch.log)"
