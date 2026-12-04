#!/bin/bash
# ═══════════════════════════════════════════════════════════════
#  Stack networking: proxy (set by the user in the first-start form)
# ═══════════════════════════════════════════════════════════════
# Dual mode:
#   • `source $STACK_DIR/scripts/proxy.sh` — from .zshrc: exports proxy env vars
#   • `bash $STACK_DIR/scripts/proxy.sh [command]` — management CLI
#
# Routing rules:
#   1. Local stack traffic (all MCP, localhost, *.local) — NEVER
#      through the proxy (no_proxy).
#   2. git → github.com — through the proxy (see `git on`).
#   3. Other terminal web traffic (brew, pip, npm, curl) — via env.
#      Add Russian services to no_proxy.
#
# Secrets live ONLY in ~/.stack-secrets.sh (outside the repo, chmod 600).
# This file contains only empty defaults and logic; no personal data.
# ═══════════════════════════════════════════════════════════════

STACK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# ═══ Secrets — NOT in this file! ═══
# Personal values are set in ~/.stack-secrets.sh (file in $HOME,
# never committed to the repo):
#   PROXY_HOST="..."  PROXY_USER="..."  PROXY_PASS="..."
#   PROXY_EXPIRES="YYYY-MM-DD HH:MM ±HHMM"
#   PROXY_HTTP_PORT="..."  PROXY_SOCKS_PORT="..."   (optional)
# The file is created by apply-first-start.sh from the form; template: first-start.template.txt.

# Personal config (secrets, not for the repo):
[ -f "$HOME/.stack-secrets.sh" ] && source "$HOME/.stack-secrets.sh"

PROXY_HOST="${PROXY_HOST:-}"

# GH_STACK_TOKEN (optional, from the form): exported for the GitHub MCP
# ({env:GH_STACK_TOKEN} in the generated config reads it from the server env)
[ -n "${GH_STACK_TOKEN:-}" ] && export GH_STACK_TOKEN

PROXY_USER="${PROXY_USER:-}"
PROXY_PASS="${PROXY_PASS:-}"
PROXY_EXPIRES="${PROXY_EXPIRES:-}"

# The form's PROXY_HOST may include the port ("host:port") — strip it:
# the ports are added below from PROXY_HTTP_PORT / PROXY_SOCKS_PORT.
if [ -n "${PROXY_HOST##*:*}" ]; then
    : # no port in PROXY_HOST
else
    _stack_host_port="${PROXY_HOST#*:}"
    PROXY_HOST="${PROXY_HOST%%:*}"
    case "$_stack_host_port" in
        ''|*[!0-9]*) ;;                      # not a bare port — ignore
        *) PROXY_HTTP_PORT="${PROXY_HTTP_PORT:-$_stack_host_port}"
           PROXY_SOCKS_PORT="${PROXY_SOCKS_PORT:-$((_stack_host_port + 1))}" ;;
    esac
    unset _stack_host_port
fi
# Default ports if the user's proxy line did not specify them and the
# form did not set them (both overridable via ~/.stack-secrets.sh):
PROXY_HTTP_PORT="${PROXY_HTTP_PORT:-50100}"
PROXY_SOCKS_PORT="${PROXY_SOCKS_PORT:-50101}"

STACK_PROXY_HOST="$PROXY_HOST"
# Credentials must be percent-encoded for URL authority (B2): special chars
# (@ : / % # ?) in user/pass would otherwise break URL parsing. Encoding goes
# through stdin — NOT argv, so the secret never shows in the process list.
_stack_urlenc() { python3 -c 'import urllib.parse, sys; print(urllib.parse.quote(sys.stdin.read().rstrip("\n"), safe=""))'; }
PROXY_USER_ENC="$(printf '%s' "$PROXY_USER" | _stack_urlenc 2>/dev/null)"
PROXY_PASS_ENC="$(printf '%s' "$PROXY_PASS" | _stack_urlenc 2>/dev/null)"
# python3 unavailable → fall back to raw creds (rare; macOS always has python3)
[ -n "$PROXY_USER_ENC" ] || PROXY_USER_ENC="$PROXY_USER"
[ -n "$PROXY_PASS_ENC" ] || PROXY_PASS_ENC="$PROXY_PASS"
# URL is built ONLY with a full secret (B2/RK1): with an empty one the
# unconditional build produced garbage "http://:@:50100". Consumers guard on
# emptiness already (git on, test, gen-config's browser_proxy, gh.sh) — empty
# values mean "no proxy, traffic goes direct".
STACK_PROXY_HTTP="" STACK_PROXY_SOCKS=""
if [ -n "$PROXY_HOST" ] && [ -n "$PROXY_USER" ] && [ -n "$PROXY_PASS" ]; then
    STACK_PROXY_HTTP="http://$PROXY_USER_ENC:$PROXY_PASS_ENC@$PROXY_HOST:$PROXY_HTTP_PORT"
    STACK_PROXY_SOCKS="socks5://$PROXY_USER_ENC:$PROXY_PASS_ENC@$PROXY_HOST:$PROXY_SOCKS_PORT"
fi
STACK_PROXY_EXPIRES="$PROXY_EXPIRES"
unset -f _stack_urlenc 2>/dev/null || true
unset PROXY_USER_ENC PROXY_PASS_ENC

_stack_proxy_export_env() {
    export STACK_PROXY_HOST STACK_PROXY_HTTP STACK_PROXY_SOCKS STACK_PROXY_EXPIRES
    if [ -n "$PROXY_HOST" ] && [ -n "$PROXY_USER" ] && [ -n "$PROXY_PASS" ]; then
        export http_proxy="$STACK_PROXY_HTTP" HTTP_PROXY="$STACK_PROXY_HTTP"
        export https_proxy="$STACK_PROXY_HTTP" HTTPS_PROXY="$STACK_PROXY_HTTP"
        export all_proxy="$STACK_PROXY_SOCKS"
        export no_proxy="localhost,127.0.0.1,::1,*.local"
        export NO_PROXY="$no_proxy"
    else
        unset http_proxy HTTP_PROXY https_proxy HTTPS_PROXY all_proxy 2>/dev/null
        export no_proxy="localhost,127.0.0.1,::1,*.local"
        export NO_PROXY="$no_proxy"
    fi
}

# Browser-facing proxy URL for generated configs (Playwright `--proxy-server`):
# http://user:pass@host:port, or EMPTY when no proxy secret is configured —
# callers treat empty as "no proxy argument" (the stack works direct).
proxy_browser_url() {
    STACK_PROXY_BROWSER_URL=""
    if [ -n "$PROXY_HOST" ] && [ -n "$PROXY_USER" ] && [ -n "$PROXY_PASS" ]; then
        STACK_PROXY_BROWSER_URL="$STACK_PROXY_HTTP"
    fi
    export STACK_PROXY_BROWSER_URL
}

_stack_proxy_expiry() {
    local epoch now diff fmt
    if [ -z "$STACK_PROXY_EXPIRES" ]; then
        echo "– Proxy: not configured (optional, the stack works direct)"
        return 0
    fi
    epoch=""
    # Accept the canonical format first, then common human variants:
    for fmt in "%Y-%m-%d %H:%M %z" "%Y-%m-%d %H:%M" "%Y-%m-%d" "%d.%m.%Y %H:%M" "%d.%m.%Y"; do
        epoch=$(date -j -f "$fmt" "$STACK_PROXY_EXPIRES" +%s 2>/dev/null) && break
    done
    if [ -z "$epoch" ]; then
        echo "❌ STACK_PROXY_EXPIRES not recognized: '$STACK_PROXY_EXPIRES' (e.g. 2026-12-22 13:30 +0300)"; return 1
    fi
    now=$(date +%s); diff=$(( (epoch - now) / 86400 ))
    if [ "$diff" -lt 0 ]; then
        echo "❌ Proxy expired! Renew the subscription (then update PROXY_* in ~/.stack-secrets.sh via first-start.txt or scripts/apply-first-start.sh)"
        return 1
    elif [ "$diff" -lt 7 ]; then
        echo "⚠️  Proxy expires in $diff days — renew the subscription"
    else
        echo "✅ Proxy valid ($diff days left), expires $STACK_PROXY_EXPIRES"
    fi
}

# ═══ CLI mode ═══
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    _stack_proxy_export_env
    case "${1:-status}" in
    status)
        if [ -n "$PROXY_HOST" ] && [ -n "$PROXY_USER" ]; then
            echo "Proxy host: $PROXY_HOST (http :$PROXY_HTTP_PORT, socks5 :$PROXY_SOCKS_PORT)"
        else
            echo "Proxy NOT configured (optional) — traffic goes direct."
            echo "To enable: fill in the proxy fields in $STACK_DIR/first-start.txt and run apply-first-start.sh"
            _stack_proxy_expiry 2>/dev/null || true
            exit 0
        fi
        _stack_proxy_expiry
        echo "env http_proxy set, no_proxy: $no_proxy"
        GIT_P=$(git config --global --get http.https://github.com.proxy 2>/dev/null)
        if [ -n "$GIT_P" ]; then
            # print host only — never echo credentials
            echo "git→github: via proxy ($(printf '%s' "$GIT_P" | sed 's|.*@||'))"
        else
            echo "git→github: direct route"
        fi
        ;;
    expiry) _stack_proxy_expiry ;;
    git)
        case "${2:-on}" in
        on)
            # Guard (R1): no proxy secret → never write a garbage
            # "http://:@host" proxy into the user's git config
            if [ -z "$PROXY_HOST" ] || [ -z "$PROXY_USER" ] || [ -z "$PROXY_PASS" ]; then
                echo "proxy not configured — git direct (nothing to do)"
                exit 0
            fi
            git config --global http.https://github.com.proxy "$STACK_PROXY_HTTP"
            echo "git → github.com via proxy ($PROXY_HOST)" ;;
        off)
            git config --global --unset http.https://github.com.proxy 2>/dev/null
            echo "git → github.com direct route" ;;
        *) echo "Usage: bash proxy.sh git [on|off]" ;;
        esac ;;
    test)
        # Triple guard (S3): a partial secret (USER without PASS/HOST) must
        # count as "not configured" — same rule as git on / _stack_proxy_export_env
        if [ -z "$PROXY_HOST" ] || [ -z "$PROXY_USER" ] || [ -z "$PROXY_PASS" ]; then
            echo "Proxy not configured (optional) — checking direct route..."
            CODE=$(curl -s --max-time 20 -o /dev/null -w '%{http_code}' https://api.github.com/zen)
            [ "$CODE" = "200" ] && echo "✅ direct GitHub access works" || echo "❌ direct access not working"
            exit 0
        fi
        echo "Checking proxy..."
        CODE=$(curl -s --max-time 20 -o /dev/null -w '%{http_code}' -x "$STACK_PROXY_HTTP" https://api.github.com/zen)
        if [ "$CODE" = "200" ]; then
            echo "✅ proxy alive ($PROXY_HOST), GitHub API responds"
            curl -s --max-time 20 -x "$STACK_PROXY_HTTP" https://ipinfo.io/json 2>/dev/null \
                | python3 -c "import json,sys; d=json.load(sys.stdin); print('   external IP:', d.get('ip'), d.get('city'), d.get('country'))" 2>/dev/null
            _stack_proxy_expiry
        else
            echo "❌ proxy not responding (code $CODE)"
            exit 1
        fi ;;
    *) echo "Usage: bash proxy.sh [status|expiry|git on|git off|test]" ;;
    esac
    exit 0
fi

# ═══ Source mode (from .zshrc) ═══
# The proxy is OPTIONAL: if personal values are not set (no
# ~/.stack-secrets.sh or empty fields) — traffic goes direct, the stack works.
# (_stack_proxy_export_env defined above is reused; the exports happen
# unconditionally at the end of this file.)
_stack_proxy_export_env
