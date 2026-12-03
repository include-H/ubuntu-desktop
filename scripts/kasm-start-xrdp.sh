#!/usr/bin/env bash
# Root-only helper: start the xrdp daemon that proxies RDP to x11vnc.
# The sudoers rule allows kasm-user to execute this script and nothing else.
set -euo pipefail

LOG=/tmp/kasm-rdp-root.log
mkdir -p /run/xrdp

log() {
  echo "$(date -Is) $*" >>"$LOG"
}

if pgrep -x xrdp >/dev/null 2>&1 && pgrep -x xrdp-sesman >/dev/null 2>&1; then
  log "xrdp and xrdp-sesman already running"
  exit 0
fi

# /run survives container stop/start in Docker, but the processes do not.
# Remove stale PID files before asking the init script to start a daemon.
if ! pgrep -x xrdp >/dev/null 2>&1; then
  rm -f /run/xrdp/xrdp.pid
fi
if ! pgrep -x xrdp-sesman >/dev/null 2>&1; then
  rm -f /run/xrdp/xrdp-sesman.pid
fi

if [ ! -x /etc/init.d/xrdp ]; then
  log "xrdp init script is missing"
  exit 1
fi

/etc/init.d/xrdp start >>"$LOG" 2>&1
sleep 1

if ! pgrep -x xrdp >/dev/null 2>&1; then
  log "xrdp did not start"
  exit 1
fi
if ! pgrep -x xrdp-sesman >/dev/null 2>&1; then
  log "xrdp started but xrdp-sesman is not running"
  exit 1
fi

log "xrdp started (xrdp=$(pgrep -x xrdp | head -n1), sesman=$(pgrep -x xrdp-sesman | head -n1))"
