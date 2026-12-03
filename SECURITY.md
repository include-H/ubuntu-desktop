# Security

## Reporting a vulnerability

Open a private security advisory in the repository, or contact the maintainer directly. Please do not publish exploit details before a fix is available.

## Deployment notes

- Change `VNC_PW` and `RDP_PASSWORD` before exposing the container to any network.
- RDP listens on `3389` and uses a self-signed TLS certificate by default. Do not publish `3389` directly to the public internet. Use a VPN, Tailscale/WireGuard, or a firewall allowlist. If you need public access, put the container behind a TLS-terminating RDP gateway.
- The web UI listens on `6901` with a self-signed certificate. Use a reverse proxy with a trusted certificate for public access.
- Edge and Baidu Netdisk are launched with `--no-sandbox` because Chromium/Electron sandboxing is unreliable in this container setup. Edge uses `--password-store=basic`, so saved passwords are not protected by a system keyring. Treat the desktop as a trusted, isolated environment and do not browse untrusted sites with it.
- The xrdp root helper is restricted by a sudoers rule to `/usr/local/bin/kasm-start-xrdp`, but xrdp itself runs as root and is a network-facing service. Keep the image updated.
- Baidu Netdisk is a proprietary third-party package downloaded at build time. The optional Wine variant runs a user-supplied Windows Thunder archive at runtime; that archive is not part of the public image. Review licenses and privacy behavior before use.
