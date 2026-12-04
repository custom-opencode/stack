#!/bin/bash
# Install/update GUI Craft Apps (ArtCraft) applications in /Applications.
# Finds fresh versions on GitHub itself and updates only the apps whose
# version changed.
#
# Run in the USER'S TERMINAL (not from OpenCode — its sandbox blocks
# hdiutil). DMGs are cached in $STACK_DIR/craft-downloads/ (gitignored):
#   bash $STACK_DIR/scripts/craft-install.sh [--force]
set -uo pipefail
# maintenance lock (same as update-all.sh) — one updater at a time
LOCK="$HOME/.stack-maintenance.lock"
trap 'exit 1' TERM INT HUP
trap 'rmdir "$LOCK" 2>/dev/null' EXIT
if ! mkdir "$LOCK" 2>/dev/null; then
    OLD_PID=$(cat "$LOCK" 2>/dev/null)
    if [ -n "$OLD_PID" ] && ! kill -0 "$OLD_PID" 2>/dev/null; then
        echo "⚠️ stale lock from dead PID $OLD_PID — removing"
        rm -rf "$LOCK" && mkdir "$LOCK"
    else
        echo "❌ Another maintenance run is active (lock: $LOCK, pid: $OLD_PID) — wait or kill it"
        exit 1
    fi
fi
printf '%s\n' "$$" > "$LOCK"

STACK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIR="$STACK_DIR/craft-downloads"
mkdir -p "$DIR" && cd "$DIR" || exit 1
FORCE=${1:-}
# CRAFT_ASSUME_YES=1: non-interactive quit of running apps (agent-run updates);
# interactive runs (user's terminal) always ask first — unsaved documents live there.
ASSUME_YES="${CRAFT_ASSUME_YES:-0}"

APPS="wordcraft gridcraft deckcraft pdfcraft figcraft"

# Latest app version from the GitHub API (tag vX.Y.Z -> X.Y.Z)
latest_ver() {
    curl -sL --max-time 30 "https://api.github.com/repos/storytold/$1/releases/latest" \
        | grep -o '"tag_name": "[^"]*"' | cut -d'"' -f4 | sed 's/^v//'
}

installed_ver() {
    # app name in /Applications: wordcraft -> WordCraft etc.
    local app
    case "$1" in
        wordcraft) app=WordCraft ;;
        gridcraft) app=GridCraft ;;
        deckcraft) app=DeckCraft ;;
        pdfcraft)  app=PdfCraft ;;
        figcraft)  app=FigCraft ;;
    esac
    [ -d "/Applications/$app.app" ] \
        && defaults read "/Applications/$app.app/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null \
        || echo ""
}

install_dmg() {
    local file=$1
    echo "── $file ..."
    local mnt app
    mnt=$(hdiutil attach -nobrowse "$file" 2>/dev/null \
        | grep '/Volumes/' | sed 's/.*\(\/Volumes\/.*\)$/\1/' | tail -1)
    if [ -z "$mnt" ]; then
        echo "   ❌ failed to mount"
        return 1
    fi
    app=$(ls -d "$mnt"/*.app 2>/dev/null | head -1)
    if [ -n "$app" ]; then
        rm -rf "/Applications/$(basename "$app")"
        cp -R "$app" /Applications/ && echo "   ✅ $(basename "$app") → /Applications/"
    else
        echo "   ❌ .app not found in $mnt"
    fi
    hdiutil detach "$mnt" -quiet 2>/dev/null
}

for name in $APPS; do
    VER=$(latest_ver "$name")
    if [ -z "$VER" ]; then
        echo "── $name: could not get version from GitHub — skipping"
        continue
    fi
    CUR=$(installed_ver "$name")
    DMG="$name-$VER-macos-universal.dmg"
    if [ "$CUR" = "$VER" ] && [ "$FORCE" != "--force" ]; then
        echo "── $name: v$VER installed, up to date"
        continue
    fi
    if [ -n "$CUR" ]; then
        echo "── $name: updating v$CUR → v$VER"
    else
        echo "── $name: installing v$VER"
    fi
    # Update flow: a running app locks its bundle — copying the new version
    # onto a running app either fails or corrupts it. Download FIRST, then
    # quit the app (with the user's consent — unsaved documents live there),
    # then install. The app relaunches on its next normal use.
    APP_BIN=$(echo "$name" | tr '[:upper:]' '[:lower:]')
    if pgrep -xq "$APP_BIN" 2>/dev/null || pgrep -fq "$name.app/Contents/MacOS/$APP_BIN" 2>/dev/null; then
        if [ "$ASSUME_YES" = "1" ]; then
            osascript -e "quit app \"$name\"" 2>/dev/null && sleep 2 && echo "   running $name: quit for the update"
        else
            printf "   %s is RUNNING — quit it for the update? Unsaved documents will be lost [y/N] " "$name"
            read -r ANS
            case "$ANS" in
                y|Y|yes|Yes)
                    osascript -e "quit app \"$name\"" 2>/dev/null && sleep 2
                    echo "   running $name: quit for the update" ;;
                *) echo "   ⏭️ skipped — install $name later: bash $0"; continue ;;
            esac
        fi
    fi
    if [ ! -f "$DIR/$DMG" ]; then
        # Asset name from the release itself (survives artifact renames);
        # prefer universal, fall back to any macos DMG, then to the template name
        DMG=$(curl -sL --max-time 30 "https://api.github.com/repos/storytold/$name/releases/latest" \
            | grep -o '"name": "[^"]*"' | cut -d'"' -f4 | grep -iE '\.dmg$' \
            | { grep -iE 'macos.*universal|universal.*macos' || true; } | head -1)
        [ -z "$DMG" ] && DMG=$(curl -sL --max-time 30 "https://api.github.com/repos/storytold/$name/releases/latest" \
            | grep -o '"name": "[^"]*"' | cut -d'"' -f4 | grep -iE 'macos.*\.dmg$' | head -1)
        [ -z "$DMG" ] && DMG="$name-$VER-macos-universal.dmg"
        curl -sfL --max-time 600 -o "$DIR/$DMG" \
            "https://github.com/storytold/$name/releases/download/v$VER/$DMG" \
            || { echo "   ❌ download failed"; continue; }
    fi
    install_dmg "$DMG"
done

echo ""
echo "Verification:"
for pair in "WordCraft wordcraft" "GridCraft gridcraft" "DeckCraft deckcraft" "PdfCraft pdfcraft" "FigCraft figcraft"; do
    set -- $pair
    V=$(installed_ver "$2")
    [ -n "$V" ] && echo "  ✅ $1 v$V" || echo "  ❌ $1 not installed"
done
echo ""
echo "CLI (headless, for MCP): $STACK_DIR/craft-cli/ — updated by setup.sh,"
echo "checked by check-all.sh and update-all.sh."
echo "After installing/updating: restart OpenCode."
