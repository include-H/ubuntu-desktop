#!/usr/bin/env bash
# Runtime installer for Windows Thunder using GE-Proton (experimental).
# Proton is still a Wine-based compatibility layer, but it carries a newer
# Wine tree and its own runtime than Ubuntu's Wine 9 package.
set -u

PROTON_DIR="${PROTON_DIR:-/opt/proton/current}"
export STEAM_COMPAT_DATA_PATH="${STEAM_COMPAT_DATA_PATH:-$HOME/.proton-thunder}"
export STEAM_COMPAT_CLIENT_INSTALL_PATH="${STEAM_COMPAT_CLIENT_INSTALL_PATH:-$HOME/.steam/steam}"
export SteamAppId=0
export SteamGameId=0
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-$HOME/.run}"

log() { printf '\n[%s] %s\n' "$(date +%H:%M:%S)" "$*"; }
pause() {
  if [ -t 0 ]; then read -r -p "Press Enter to close..." _ || true; fi
}

find_exe() {
  find "$HOME/Downloads" "$HOME/Desktop" /download /mnt/Media \
    -maxdepth 5 -type f -path '*/Program/Thunder.exe' -print -quit 2>/dev/null || true
}

if [ ! -x "$PROTON_DIR/proton" ]; then
  log "Proton not found at $PROTON_DIR; use the :proton image variant."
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
  log "Thunder.exe not found. Put Thunder.zip in $HOME/Downloads or /mnt/Media."
  pause
  exit 1
fi

THUNDER_DIR="$(dirname "$(dirname "$EXE")")"
log "Thunder: $THUNDER_DIR"
log "Proton: $PROTON_DIR"
log "Proton prefix data: $STEAM_COMPAT_DATA_PATH"

mkdir -p "$STEAM_COMPAT_DATA_PATH" "$STEAM_COMPAT_CLIENT_INSTALL_PATH" \
         "$HOME/Downloads/迅雷下载" "$HOME/.run"
chmod 700 "$HOME/.run" 2>/dev/null || true

# Point Thunder's default download path at the mounted Downloads directory.
# Proton prefixes use Z: for the Unix root, so avoid depending on D: existing.
if [ -f "$THUNDER_DIR/Profiles/config.json" ] && command -v python3 >/dev/null 2>&1; then
  python3 - "$THUNDER_DIR/Profiles/config.json" <<'PY' || true
import json, sys
p = sys.argv[1]
try:
    data = json.load(open(p, encoding='utf-8'))
except Exception:
    sys.exit(0)
target = r'Z:\home\kasm-user\Downloads'
for section in ('TaskDefaultSettings',):
    if section in data and isinstance(data[section], dict):
        for key in ('InitPath', 'DefaultPath'):
            data[section][key] = target
json.dump(data, open(p, 'w', encoding='utf-8'), ensure_ascii=False, indent=2)
PY
fi

LAUNCHER="$HOME/.local/bin/thunder-proton"
mkdir -p "$(dirname "$LAUNCHER")"
cat >"$LAUNCHER" <<EOF
#!/usr/bin/env bash
set -u
export STEAM_COMPAT_DATA_PATH="$STEAM_COMPAT_DATA_PATH"
export STEAM_COMPAT_CLIENT_INSTALL_PATH="$STEAM_COMPAT_CLIENT_INSTALL_PATH"
export SteamAppId=0
export SteamGameId=0
export XDG_RUNTIME_DIR="\${XDG_RUNTIME_DIR:-$HOME/.run}"
cd "$THUNDER_DIR/Program" || exit 1

if [ -x "$PROTON_DIR/proton" ]; then
  "$PROTON_DIR/proton" run "$EXE"
  status=\$?
  if [ "\$status" -eq 0 ]; then exit 0; fi
  printf '\n[thunder-proton] proton run exited with %s; trying bundled wine...\n' "\$status"
fi

if [ -x "$PROTON_DIR/files/bin/wine" ]; then
  export WINEPREFIX="$STEAM_COMPAT_DATA_PATH/pfx"
  exec "$PROTON_DIR/files/bin/wine" "$EXE"
fi

printf '\n[thunder-proton] No Proton/Wine executable found under %s\n' "$PROTON_DIR"
exit 1
EOF
chmod 755 "$LAUNCHER"

DESKTOP="$HOME/Desktop/Thunder (Proton).desktop"
cat >"$DESKTOP" <<EOF
[Desktop Entry]
Type=Application
Name=Thunder (Proton)
Comment=Windows Thunder 12 under GE-Proton
Exec=$LAUNCHER
Icon=$THUNDER_DIR/Program/Thunder11.ico
Terminal=false
Categories=Network;
EOF
chmod +x "$DESKTOP"
if command -v gio >/dev/null 2>&1; then
  gio set "$DESKTOP" metadata::xfce-exe-checksum "$(sha256sum "$DESKTOP" | awk '{print $1}')" 2>/dev/null || true
fi

log "Done. Double-click 'Thunder (Proton)' on the desktop."
log "First launch creates the Proton prefix and may take a while."
log "Do not run !)绿化.cmd."
pause
