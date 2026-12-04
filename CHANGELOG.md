# Changelog

## Unreleased

- Added an experimental `proton` image variant using GE-Proton 11 for the Windows Thunder compatibility test. Thunder.zip is still supplied at runtime and is not baked into the image.
- Added a Proton launcher with a direct bundled-Wine fallback for containers where `proton run` cannot start its runtime.
- Fixed Edge failing on first launch with a fresh profile on Ubuntu 24.04 (`SIGTRAP` / `trap int3`) by bootstrapping a profile with Edge 144 under Xvfb, then upgrading to the current stable.
- Added Edge launch flags `--disable-gpu --disable-dev-shm-usage --disable-breakpad` and automatic profile seeding for persistent homes.

## 2.0.0 - 2026-12-03

- Rebased on Kasm Workspaces 1.18.0 / Ubuntu 24.04 (Noble).
- Added shared-session RDP: x11vnc mirrors the KasmVNC X display and xrdp proxies RDP to it, so the web UI and RDP show the same desktop.
- Fixed xrdp restart after container stop/start (stale `/run/xrdp` PID files) and added a supervisor loop.
- Replaced Google Chrome and VS Code with Microsoft Edge; removed the broken VS Code shortcut.
- Updated Baidu Netdisk to 8.9.7.
- Switched qBittorrent to the Ubuntu archive package.
- Added a `wine` image variant with a runtime Windows Thunder installer; the green archive is never baked into the image.
- Set the system locale to `zh_CN.UTF-8` with Chinese language packs.
- Disabled unused Kasm smartcard/gamepad services to stop the pcscd restart loop and missing-input log spam.
- Switched the default font to LXGW WenKai (霞鹜文楷) and the input method to Fcitx 5 + Rime (rime-ice / 雾凇拼音), with precompiled dictionaries and a z/zh、c/ch、s/sh fuzzy-pinyin patch.
- Fixed duplicate Fcitx autostart and missing `XDG_RUNTIME_DIR`.
- Removed the Linux Xunlei package and the bundled 49MB deb.
- Added `.dockerignore`, Docker Compose, OCI labels, and a modern GitHub Actions workflow with PR smoke tests and image tags.
