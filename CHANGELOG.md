# Changelog

## 2.0.0 - 2026-12-03

- Rebased on Kasm Workspaces 1.18.0 / Ubuntu 24.04 (Noble).
- Added shared-session RDP: x11vnc mirrors the KasmVNC X display and xrdp proxies RDP to it, so the web UI and RDP show the same desktop.
- Fixed xrdp restart after container stop/start (stale `/run/xrdp` PID files) and added a supervisor loop.
- Updated Google Chrome and Visual Studio Code to build-time latest.
- Updated Baidu Netdisk to 8.9.7 and Xunlei to 1.0.0.5.
- Switched qBittorrent to the Ubuntu archive package.
- Switched the default font to LXGW WenKai (霞鹜文楷) and the input method to Fcitx 5 + Rime (rime-ice / 雾凇拼音), with precompiled dictionaries and a z/zh、c/ch、s/sh fuzzy-pinyin patch.
- Fixed duplicate Fcitx autostart, missing `XDG_RUNTIME_DIR`, and the broken VS Code desktop shortcut.
- Removed the bundled 49MB Xunlei deb and the hard-coded Aliyun `sources.list`.
- Added `.dockerignore`, Docker Compose, OCI labels, and a modern GitHub Actions workflow with PR smoke tests and image tags.
