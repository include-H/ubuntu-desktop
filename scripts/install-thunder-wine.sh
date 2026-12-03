#!/usr/bin/env bash
# Runtime installer for the Windows Thunder portable build under Wine.
# The green archive is NOT part of the image. Put Thunder.zip in Downloads
# (or mount /mnt/Media) and run this script from the desktop shortcut.
set -u

export WINEPREFIX="${WINEPREFIX:-$HOME/.wine-thunder}"
export WINEARCH=win32
export WINEDLLOVERRIDES="${WINEDLLOVERRIDES:-mscoree,mshtml=}"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-$HOME/.run}"

log() { printf '\n[%s] %s\n' "$(date +%H:%M:%S)" "$*"; }
pause() {
  if [ -t 0 ]; then
    read -r -p "Press Enter to close..." _ || true
  fi
}

find_exe() {
  find "$HOME/Downloads" "$HOME/Desktop" /download /mnt/Media \
    -maxdepth 5 -type f -path '*/Program/Thunder.exe' -print -quit 2>/dev/null || true
}

if ! command -v wine >/dev/null 2>&1; then
  log "wine is not installed in this image. Use the :wine variant."
  pause
  exit 1
fi

EXE="$(find_exe)"
if [ -z "$EXE" ]; then
  for z in "$HOME/Downloads/Thunder.zip" "/download/Thunder.zip" "/mnt/Media/Thunder.zip"; do
    [ -f "$z" ] || continue
    log "Unzipping $z to $HOME/Downloads ..."
    mkdir -p "$HOME/Downloads"
    unzip -q -o "$z" -d "$HOME/Downloads" || true
    EXE="$(find_exe)"
    [ -n "$EXE" ] && break
  done
fi

if [ -z "$EXE" ]; then
  log "Thunder.exe not found."
  log "Put Thunder.zip in $HOME/Downloads, or unzip it so that"
  log "$HOME/Downloads/Thunder/Program/Thunder.exe exists."
  pause
  exit 1
fi

THUNDER_DIR="$(dirname "$(dirname "$EXE")")"
log "Thunder: $THUNDER_DIR"
log "Wine prefix: $WINEPREFIX"

if [ ! -f "$WINEPREFIX/system.reg" ]; then
  log "Initializing 32-bit Wine prefix (first run only)..."
  mkdir -p "$WINEPREFIX"
  wineboot -u || log "wineboot returned an error; continuing"
  wine reg add 'HKCU\Software\Wine' /v Version /d win10 /f >/dev/null 2>&1 || true
fi

# Let D:\迅雷下载 point at the real Downloads directory.
mkdir -p "$HOME/Downloads/迅雷下载" "$WINEPREFIX/dosdevices"
rm -rf "$WINEPREFIX/dosdevices/d:" 2>/dev/null || true
ln -s "$HOME/Downloads" "$WINEPREFIX/dosdevices/d:"

THUNDER_WIN="$(winepath -w "$THUNDER_DIR" 2>/dev/null || true)"
EXE_WIN="$(winepath -w "$EXE" 2>/dev/null || true)"
case "$THUNDER_WIN" in */) ;; *) THUNDER_WIN="${THUNDER_WIN}\\" ;; esac

# Minimal registry entries used by Thunder's shell integration. We deliberately
# do not run !)绿化.cmd: it edits the Wine hosts file and installs BHO/IE hooks.
wine reg add 'HKCU\Software\Thunder Network\ThunderOem\thunder_backwnd' /v dir /d "$THUNDER_WIN" /f >/dev/null 2>&1 || true
wine reg add 'HKCU\Software\Thunder Network\ThunderOem\thunder_backwnd' /v instdir /d "$THUNDER_WIN" /f >/dev/null 2>&1 || true
wine reg add 'HKCU\Software\Thunder Network\ThunderOem\thunder_backwnd' /v Path /d "$EXE_WIN" /f >/dev/null 2>&1 || true
wine reg add 'HKCU\Software\Thunder Network\ThunderOem\thunder_backwnd' /v Version /d '12.4.12.4002' /f >/dev/null 2>&1 || true

DESKTOP="$HOME/Desktop/Thunder (Wine).desktop"
cat >"$DESKTOP" <<EOF
[Desktop Entry]
Type=Application
Name=Thunder (Wine)
Comment=Windows Thunder 12 under Wine
Exec=env WINEPREFIX=$WINEPREFIX WINEARCH=win32 WINEDLLOVERRIDES="mscoree,mshtml=" wine "$EXE"
Icon=$THUNDER_DIR/Program/Thunder11.ico
Terminal=false
Categories=Network;
EOF
chmod +x "$DESKTOP"
if command -v gio >/dev/null 2>&1; then
  gio set "$DESKTOP" metadata::xfce-exe-checksum "$(sha256sum "$DESKTOP" | awk '{print $1}')" 2>/dev/null || true
fi

log "Done. Double-click 'Thunder (Wine)' on the desktop."
log "Do not run !)绿化.cmd; it is a Windows repack helper and is not needed here."
pause
