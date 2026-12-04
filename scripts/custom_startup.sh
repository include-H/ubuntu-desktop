#!/usr/bin/env bash
# Kasm custom startup hook (runs as user 1000).
#
# RDP and KasmVNC share the same X display:
#   KasmVNC  -> X display :1 (web UI on 6901)
#   x11vnc   -> localhost:5902, mirrors display :1
#   xrdp     -> 0.0.0.0:3389, proxies RDP to localhost:5902
#
# The custom startup process must stay alive because Kasm's supervisor treats
# an exited custom_startup.sh as a failed service and restarts it.
set -u

LOG=/tmp/kasm-rdp.log
log() {
  printf '[%s] %s\n' "$(date -Is)" "$*" | tee -a "$LOG"
}

# Some Kasm versions do not create XDG_RUNTIME_DIR. Fcitx5 and several GTK
# components need it for their session bus/sockets.
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-$HOME/.run}"
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"

# Remove/repair broken desktop shortcuts left behind by a failed package
# update. Kasm's trustdesktop script otherwise prints sha256sum errors.
for f in "$HOME"/Desktop/*.desktop; do
  if [ ! -e "$f" ]; then
    base="$(basename "$f")"
    target="$(find /usr/share/applications -maxdepth 1 -name "$base" -print -quit)"
    if [ -n "$target" ]; then
      ln -sf "$target" "$f"
    else
      rm -f "$f"
      log "removed broken desktop shortcut: $base"
      continue
    fi
  fi
  # Mark launchers as trusted for Xfce; Kasm's trustdesktop only does this
  # once and skips subsequent boots when gvfs metadata already exists.
  if command -v gio >/dev/null 2>&1; then
    gio set -t string "$f" metadata::xfce-exe-checksum \
      "$(sha256sum "$f" | awk '{print $1}')" 2>/dev/null || true
  fi
done

# LXGW WenKai is installed system-wide and preferred by fontconfig. Xfce keeps
# its own font setting, so update it for the current shared desktop as well.
if command -v xfconf-query >/dev/null 2>&1; then
  xfconf-query -c xsettings -p /Gtk/FontName -s "LXGW WenKai 10" >/dev/null 2>&1 || true
  xfconf-query -c xfwm4 -p /general/title_font -s "LXGW WenKai 10" >/dev/null 2>&1 || true
fi

# If an existing persistent home predates the Rime layer, seed it from the
# image's default profile so users do not have to wipe their volume.
RIME_HOME="$HOME/.local/share/fcitx5/rime"
RIME_DEFAULT="/home/kasm-default-profile/.local/share/fcitx5/rime"
if [ ! -f "$RIME_HOME/rime_ice.schema.yaml" ] && [ -f "$RIME_DEFAULT/rime_ice.schema.yaml" ]; then
  mkdir -p "$RIME_HOME" && cp -a "$RIME_DEFAULT/." "$RIME_HOME/" && log "seeded Rime data into $RIME_HOME"
fi

# Recent Edge builds crash on first launch with a brand-new profile on
# Ubuntu 24.04. The image ships an initialized profile from Edge 144; seed it
# into a persistent/empty home as well.
EDGE_HOME="$HOME/.config/microsoft-edge"
EDGE_DEFAULT="/home/kasm-default-profile/.config/microsoft-edge"
if [ ! -f "$EDGE_HOME/Local State" ] && [ -f "$EDGE_DEFAULT/Local State" ]; then
  mkdir -p "$EDGE_HOME" "$HOME/.cache/microsoft-edge"
  cp -a "$EDGE_DEFAULT/." "$EDGE_HOME/" && log "seeded Edge profile into $EDGE_HOME"
fi

# Make Fcitx5 reload the Rime profile once the desktop session is up.
if command -v fcitx5-remote >/dev/null 2>&1; then
  fcitx5-remote -r >/dev/null 2>&1 || true
fi

if [ "${RDP_ENABLED:-true}" != "true" ]; then
  log "RDP disabled (RDP_ENABLED=${RDP_ENABLED:-})"
  exec sleep infinity
fi

PASSWORD="${RDP_PASSWORD:-${VNC_PW:-}}"
if [ -z "$PASSWORD" ]; then
  log "RDP disabled: set RDP_PASSWORD or VNC_PW"
  exec sleep infinity
fi

if [ "${#PASSWORD}" -gt 8 ]; then
  log "warning: VNC authentication uses the first 8 characters of the password"
fi

TARGET_DISPLAY="${DISPLAY:-:1}"
case "$TARGET_DISPLAY" in
  *.*) TARGET_DISPLAY="${TARGET_DISPLAY%%.*}" ;;
esac

# Wait for the KasmVNC X server to become available.
for _ in $(seq 1 60); do
  if DISPLAY="$TARGET_DISPLAY" xdpyinfo >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

if ! DISPLAY="$TARGET_DISPLAY" xdpyinfo >/dev/null 2>&1; then
  log "X display $TARGET_DISPLAY is not ready; RDP not started"
  exec sleep infinity
fi

mkdir -p "$HOME/.x11vnc"
umask 077

if ! x11vnc -storepasswd "$PASSWORD" "$HOME/.x11vnc/passwd" >/dev/null 2>&1; then
  log "failed to create the x11vnc password file"
  exec sleep infinity
fi

X11VNC_ARGS=(
  -display "$TARGET_DISPLAY"
  -localhost
  -rfbport 5902
  -rfbauth "$HOME/.x11vnc/passwd"
  -forever
  -shared
  -repeat
  -noxdamage
  -nosel
  -o "$HOME/.x11vnc/x11vnc.log"
)

if ! pgrep -x x11vnc >/dev/null 2>&1; then
  log "starting x11vnc on display $TARGET_DISPLAY (localhost:5902)"
  if ! x11vnc "${X11VNC_ARGS[@]}" -auth guess -bg >>"$LOG" 2>&1; then
    log "x11vnc failed with -auth guess"
  fi
  sleep 1
  if ! pgrep -x x11vnc >/dev/null 2>&1 && [ -f "$HOME/.Xauthority" ]; then
    log "retrying x11vnc with $HOME/.Xauthority"
    x11vnc "${X11VNC_ARGS[@]}" -auth "$HOME/.Xauthority" -bg >>"$LOG" 2>&1 || true
    sleep 1
  fi
  if ! pgrep -x x11vnc >/dev/null 2>&1; then
    log "retrying x11vnc without an explicit -auth file"
    x11vnc "${X11VNC_ARGS[@]}" -bg >>"$LOG" 2>&1 || true
    sleep 1
  fi
fi

if ! pgrep -x x11vnc >/dev/null 2>&1; then
  log "x11vnc is not running; xrdp will not be started"
  exec sleep infinity
fi

# Wait for the local VNC socket before starting xrdp.
for _ in $(seq 1 20); do
  if timeout 1 bash -c '</dev/tcp/127.0.0.1/5902' 2>/dev/null; then
    break
  fi
  sleep 0.5
done

start_xrdp() {
  if sudo -n /usr/local/bin/kasm-start-xrdp >>"$LOG" 2>&1; then
    log "xrdp is running on port 3389"
  else
    log "failed to start xrdp"
  fi
}

start_xrdp

# Keep xrdp alive even after a container stop/start with stale PID files, or a
# crash caused by an individual RDP client.
while true; do
  sleep 30
  if ! pgrep -x xrdp >/dev/null 2>&1; then
    log "xrdp is not running; restarting"
    start_xrdp
  fi
done
