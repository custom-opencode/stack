#!/bin/bash
# Shared maintenance-script helpers (audit 2026-12-04, reviewer iter.1).
# Source this file, then call stack_lock_acquire. The lock is released by the
# EXIT trap installed by stack_lock_acquire — scripts need no extra cleanup.
#
# IMPORTANT (reviewer B2): stack_lock_acquire installs the EXIT trap itself.
# A script that ALSO needs EXIT cleanup (e.g. temp files) must CHAIN both
# actions into ONE trap after acquiring — a second `trap ... EXIT` overwrites
# the release trap and the lock would leak.
#
# Usage:
#   source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
#   stack_lock_acquire        # one maintainer at a time (or exit)

# Maintenance monopoly: only ONE maintenance run across all sessions at a time
# (brew/npm locks are not reentrant; two parallel leads would corrupt state).
# Override the path only for tests via STACK_LOCK.
stack_lock_acquire() {
    local lock="${STACK_LOCK:-$HOME/.stack-maintenance.lock}"
    trap 'exit 1' TERM INT HUP
    if ! mkdir "$lock" 2>/dev/null; then
        # PID lives INSIDE the lock dir ($lock/pid): printf > $lock would fail
        # ("Is a directory") and stale-detection never worked (pre-existing bug)
        local old_pid
        old_pid=$(cat "$lock/pid" 2>/dev/null)
        # Re-entrant: setup/update-all run consolidate-skills/sync-agents as
        # children — a child must not defer against its own maintenance run.
        # The exported STACK_LOCK_HELD_BY marker covers ANY nesting depth
        # (env is inherited by grandchildren); the $PPID check covers depth 1
        # when the marker was lost (daemonized child drops the env — known
        # limitation, a deep daemonized child would defer again, which is the
        # safe failure mode).
        if [ "$old_pid" = "${STACK_LOCK_HELD_BY:-}" ] \
           || [ "$old_pid" = "$$" ] || [ "$old_pid" = "$PPID" ]; then
            return 0
        fi
        # Empty or garbled pid file = stale (nobody to kill -0) — otherwise a
        # broken pid file would deadlock every future run (reviewer K1)
        if [ -z "$old_pid" ] || ! [[ "$old_pid" =~ ^[0-9]+$ ]] \
           || ! kill -0 "$old_pid" 2>/dev/null; then
            echo "⚠️ stale lock (${old_pid:+dead PID $old_pid, }no live holder) — removing"
            rm -rf "$lock"
            mkdir "$lock" || { echo "❌ cannot recreate lock dir $lock"; exit 1; }
        else
            echo "❌ Another maintenance run is active (lock: $lock, pid: $old_pid) — wait or kill it"
            exit 1
        fi
    fi
    printf '%s\n' "$$" > "$lock/pid"
    export STACK_LOCK_HELD_BY=$$   # re-entrancy marker for nested scripts
    trap 'stack_lock_release' EXIT
}

# Release ONLY the lock this process owns (pid file == $$). A re-entrant child
# must never release its parent's lock, even when it inherits a chained EXIT
# trap (reviewer B2/B3-iter2).
stack_lock_release() {
    local lock="${STACK_LOCK:-$HOME/.stack-maintenance.lock}"
    [ "$(cat "$lock/pid" 2>/dev/null)" = "$$" ] || return 0
    rm -f "$lock/pid"
    # || true: stray junk in the lock dir must not flip the exit code of a
    # successful run (reviewer C2) — in the normal case the dir is empty
    # here, so it is removed
    rmdir "$lock" 2>/dev/null || true
    unset STACK_LOCK_HELD_BY   # child processes must not inherit the marker (C3)
}

# Highest-versioned .app from a glob list (ParaView-6.2.0.app vs ParaView.app).
# PRIMARY: python3 — deterministic and handles names with spaces; sort -V is
# only a fallback (python3 absent). In the sort -V branch, versionless names
# (ParaView.app) are dropped when any versioned candidate exists — sort -V
# ranks "ParaView.app" above "ParaView-6.9.app", which would diverge from the
# python branch (reviewer R1, задача 2 итерация 2).
stack_highest_version_app() { # $1 = newline-separated app paths
    local list="$1"
    [ -n "$list" ] || return 0
    if python3 -c '' 2>/dev/null; then
        # Lines, never word-splitting: .app names may contain spaces (reviewer C1).
        # Version = first dotted numeric group in the BASE NAME ("ParaView-6.10
        # Test.app" → 6.10); spaces around it are irrelevant.
        printf '%s\n' "$list" | python3 -c '
import sys, re
entries = sys.stdin.read().splitlines()
def key(s):
    name = s.rstrip("/").rsplit("/", 1)[-1]
    m = re.search(r"\d+(?:\.\d+)+", name) or re.search(r"\d+", name)
    return [int(x) for x in m.group(0).split(".")] if m else []
print(max(entries, key=key))'
    elif printf '1.9\n1.10\n' | sort -V 2>/dev/null | head -1 | grep -q '^1\.9$'; then
        local verced
        # Filter on the BASE NAME (like the python branch), not the whole line:
        # a versionless basename inside a versioned DIRECTORY path
        # (/some/shared/ParaView.app) has no version and must be droppable.
        verced=$(printf '%s\n' "$list" | grep -E '/[^/]*[0-9]')
        if [ -n "$verced" ]; then list="$verced"; fi   # normalization, see comment above
        printf '%s\n' "$list" | sort -V | tail -1
    else
        printf '%s\n' "$list" | head -1
    fi
}

# Expand a leading ~ / ~/... to $HOME without eval (paths may come from user
# input or manifests — never eval untrusted strings).
stack_expand_tilde() {
    case "$1" in
        "~")    printf '%s\n' "$HOME" ;;
        "~/"*)  printf '%s\n' "$HOME/${1#\~/}" ;;
        *)      printf '%s\n' "$1" ;;
    esac
}
