#!/usr/bin/env bash
# Root-only helper: start the xrdp daemon that proxies RDP to x11vnc.
# The sudoers rule allows kasm-user to execute this script and nothing else.
set -euo pipefail

LOG=/tmp/kasm-rdp-root.log
mkdir -p /run/xrdp

if pgrep -x xrdp >/dev/null 2>&1; then
  echo "xrdp already running" >>"$LOG"
  exit 0
fi

if [ ! -x /etc/init.d/xrdp ]; then
  echo "xrdp init script is missing" >>"$LOG"
  exit 1
fi

/etc/init.d/xrdp start >>"$LOG" 2>&1
sleep 1

if ! pgrep -x xrdp >/dev/null 2>&1; then
  echo "xrdp did not start" >>"$LOG"
  exit 1
fi

echo "xrdp started" >>"$LOG"
