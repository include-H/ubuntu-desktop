# syntax=docker/dockerfile:1.7

ARG KASM_IMAGE=core-ubuntu-noble
ARG KASM_VERSION=1.18.0

FROM kasmweb/${KASM_IMAGE}:${KASM_VERSION}

LABEL org.opencontainers.image.title="ubuntu-desktop" \
      org.opencontainers.image.description="Ubuntu download desktop with Microsoft Edge, Baidu Netdisk, qBittorrent, KasmVNC and shared-session RDP" \
      org.opencontainers.image.source="https://github.com/colin-chang/ubuntu-desktop" \
      org.opencontainers.image.licenses="MIT"

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ENV DEBIAN_FRONTEND=noninteractive \
    RDP_ENABLED=true \
    XDG_RUNTIME_DIR=/tmp/runtime-kasm \
    KASM_SVC_SMARTCARD=0 \
    KASM_SVC_GAMEPAD=0

ARG UBUNTU_CODENAME=noble
ARG APT_MIRROR=""
ARG BAIDU_VERSION=8.9.7
ARG WITH_WINE=false
ARG WITH_PROTON=false
ARG PROTON_VERSION=GE-Proton11-12
ARG EDGE_BOOTSTRAP_VERSION=144.0.3719.115
ARG LXGW_VERSION=1.530
ARG LXGW_REGULAR_SHA256=2d73eea94ad808999d90c0000c239a84a33b09d4bc6ab6c5b8bbf1eda8a7fc8b
ARG LXGW_MEDIUM_SHA256=f4b8a34d1f838fe411540cb7c97b1c384ac9738a876c4104500bc42508b2312a
ARG RIME_ICE_REPO=https://github.com/iDvel/rime-ice.git

# Optional China mirror. Example:
#   --build-arg APT_MIRROR=mirrors.aliyun.com
RUN if [ -n "$APT_MIRROR" ]; then \
      sed -i -E "s|https?://(archive|security)\.ubuntu\.com/ubuntu|http://${APT_MIRROR}/ubuntu|g" \
        /etc/apt/sources.list /etc/apt/sources.list.d/*.sources 2>/dev/null || true; \
    fi

# System packages, desktop dependencies, Chinese input method, and the RDP stack.
# x11vnc mirrors the existing KasmVNC X display; xrdp acts as an RDP-to-VNC proxy.
RUN apt-get update \
 && if [ "$UBUNTU_CODENAME" = "noble" ]; then \
      GTK2="libgtk2.0-0t64"; \
      GTKMM="libgtkmm-2.4-1t64"; \
      ASOUND="libasound2t64"; \
    else \
      GTK2="libgtk2.0-0"; \
      GTKMM="libgtkmm-2.4-1v5"; \
      ASOUND="libasound2"; \
    fi \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl wget git gnupg fontconfig \
      locales language-pack-zh-hans language-pack-gnome-zh-hans \
      xdg-utils fonts-liberation fonts-noto-color-emoji \
      x11-utils x11-xserver-utils dbus-x11 \
      x11vnc xrdp sudo \
      qbittorrent \
      fcitx5 fcitx5-rime fcitx5-frontend-gtk3 fcitx5-frontend-qt5 im-config \
      librime-plugin-lua librime-bin \
      "$GTK2" "$GTKMM" "$ASOUND" \
      libdbus-glib-1-2 libxtst6 libnss3 libxss1 libgbm1 libu2f-udev libvulkan1 \
 && (getent group ssl-cert >/dev/null || groupadd --system ssl-cert) \
 && (adduser xrdp ssl-cert 2>/dev/null || true) \
 && test -n "$(find /usr/lib -name libvnc.so -print -quit)" \
 && (grep -q '^zh_CN.UTF-8' /etc/locale.gen || echo 'zh_CN.UTF-8 UTF-8' >>/etc/locale.gen) \
 && locale-gen zh_CN.UTF-8 \
 && update-locale LANG=zh_CN.UTF-8 LANGUAGE=zh_CN:zh LC_ALL=zh_CN.UTF-8 \
 && rm -rf /var/lib/apt/lists/*

ENV LANG=zh_CN.UTF-8 \
    LANGUAGE=zh_CN:zh \
    LC_ALL=zh_CN.UTF-8

# KasmVNC's startup script normally forces LANGUAGE to LC_ALL. Preserve the
# zh_CN:zh fallback list when a non-English locale is requested.
RUN sed -i 's|export LANGUAGE=${LC_ALL}|export LANGUAGE=${LANGUAGE:-${LC_ALL}}|' /dockerstartup/vnc_startup.sh

RUN mkdir -p /home/kasm-user/Desktop /home/kasm-default-profile/Desktop /tmp/runtime-kasm \
 && chown 1000:0 /tmp/runtime-kasm \
 && chmod 700 /tmp/runtime-kasm

# LXGW WenKai (霞鹜文楷)
RUN mkdir -p /usr/share/doc/lxgw-wenkai
COPY configs/99-lxgw-wenkai.conf /etc/fonts/conf.d/99-lxgw-wenkai.conf
COPY licenses/LXGW-WenKai-OFL.txt /usr/share/doc/lxgw-wenkai/OFL.txt
RUN mkdir -p /usr/share/fonts/truetype/lxgw-wenkai \
 && wget -q --timeout=180 --tries=3 -O /tmp/LXGWWenKai-Regular.ttf \
      "https://github.com/lxgw/LxgwWenKai/releases/download/v${LXGW_VERSION}/LXGWWenKai-Regular.ttf" \
 && wget -q --timeout=180 --tries=3 -O /tmp/LXGWWenKai-Medium.ttf \
      "https://github.com/lxgw/LxgwWenKai/releases/download/v${LXGW_VERSION}/LXGWWenKai-Medium.ttf" \
 && printf '%s  %s\n' \
      "${LXGW_REGULAR_SHA256}" /tmp/LXGWWenKai-Regular.ttf \
      "${LXGW_MEDIUM_SHA256}" /tmp/LXGWWenKai-Medium.ttf \
      | sha256sum -c - \
 && install -m 0644 /tmp/LXGWWenKai-Regular.ttf /tmp/LXGWWenKai-Medium.ttf /usr/share/fonts/truetype/lxgw-wenkai/ \
 && rm -f /tmp/LXGWWenKai-*.ttf \
 && fc-cache -f

# Microsoft Edge (Chromium). Recent Edge Stable builds crash with SIGTRAP on
# first launch when ~/.config/microsoft-edge does not exist on Ubuntu 24.04
# (MicrosoftEdge/DevTools#429). Bootstrap a profile with the last known-good
# 144 build under Xvfb, then upgrade to the current stable. The initialized
# profile is shipped in both the user home and the Kasm default profile.
RUN install -d /etc/apt/keyrings \
 && curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor -o /etc/apt/keyrings/microsoft.gpg \
 && printf '%s\n' 'deb [arch=amd64 signed-by=/etc/apt/keyrings/microsoft.gpg] https://packages.microsoft.com/repos/edge stable main' \
      > /etc/apt/sources.list.d/microsoft-edge.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends xvfb xauth \
 && curl -fL --retry 3 --retry-delay 5 --max-time 600 \
      -o /tmp/edge-bootstrap.deb \
      "https://packages.microsoft.com/repos/edge/pool/main/m/microsoft-edge-stable/microsoft-edge-stable_${EDGE_BOOTSTRAP_VERSION}-1_amd64.deb" \
 && apt-get install -y /tmp/edge-bootstrap.deb \
 && mkdir -p /home/kasm-user/.config /home/kasm-default-profile/.config \
 && (timeout 45 xvfb-run -a /usr/bin/microsoft-edge-stable \
       --no-sandbox --disable-gpu --disable-dev-shm-usage --disable-breakpad \
       --password-store=basic \
       --user-data-dir=/home/kasm-default-profile/.config/microsoft-edge \
       about:blank >/tmp/edge-bootstrap.log 2>&1 || true) \
 && test -f "/home/kasm-default-profile/.config/microsoft-edge/Local State" \
 && rm -rf /home/kasm-user/.config/microsoft-edge \
 && cp -a /home/kasm-default-profile/.config/microsoft-edge /home/kasm-user/.config/ \
 && apt-get install -y --only-upgrade microsoft-edge-stable \
 && rm -f /tmp/edge-bootstrap.deb \
 && rm -rf /var/lib/apt/lists/* \
 && EDGE_DESKTOP="$(find /usr/share/applications -maxdepth 1 -iname '*edge*.desktop' -print -quit)" \
 && [ -n "$EDGE_DESKTOP" ] \
 && sed -i 's|^Exec=/usr/bin/microsoft-edge-stable|Exec=/usr/bin/microsoft-edge-stable --no-sandbox --disable-gpu --disable-dev-shm-usage --disable-breakpad --password-store=basic --lang=zh-CN|' "$EDGE_DESKTOP" \
 && install -m 0644 "$EDGE_DESKTOP" /home/kasm-user/Desktop/microsoft-edge.desktop \
 && install -m 0644 "$EDGE_DESKTOP" /home/kasm-default-profile/Desktop/microsoft-edge.desktop

# Baidu Netdisk. The CDN is occasionally unreachable from CI runners, so use
# IPv4 with several retries instead of a single wget.
RUN for i in $(seq 1 6); do \
      echo "Downloading Baidu Netdisk (attempt $i)"; \
      if curl -4 -fL --retry 3 --retry-delay 5 --retry-all-errors \
           --connect-timeout 30 --max-time 600 \
           -o /tmp/baidunetdisk.deb \
           "https://issuepcdn.baidupcs.com/issue/netdisk/LinuxGuanjia/${BAIDU_VERSION}/baidunetdisk_${BAIDU_VERSION}_amd64.deb"; then \
        break; \
      fi; \
      sleep 15; \
    done \
 && test -s /tmp/baidunetdisk.deb \
 && apt-get update \
 && apt-get install -y /tmp/baidunetdisk.deb \
 && rm -rf /tmp/baidunetdisk.deb /var/lib/apt/lists/* \
 && BAIDU_DESKTOP="$(find /usr/share/applications -maxdepth 1 -iname '*baidu*.desktop' -print -quit)" \
 && [ -n "$BAIDU_DESKTOP" ] \
 && ln -sf "$BAIDU_DESKTOP" /home/kasm-user/Desktop/baidunetdisk.desktop \
 && ln -sf "$BAIDU_DESKTOP" /home/kasm-default-profile/Desktop/baidunetdisk.desktop

# qBittorrent shortcut (package comes from the Ubuntu repository)
RUN QBIT_DESKTOP="$(find /usr/share/applications -maxdepth 1 -iname '*qbittorrent*.desktop' -print -quit)" \
 && [ -n "$QBIT_DESKTOP" ] \
 && ln -sf "$QBIT_DESKTOP" /home/kasm-user/Desktop/qbittorrent.desktop \
 && ln -sf "$QBIT_DESKTOP" /home/kasm-default-profile/Desktop/qbittorrent.desktop

# Rime / 雾凇拼音 data for Fcitx5 (user data dir: ~/.local/share/fcitx5/rime)
COPY scripts/install-rime-ice.sh /tmp/install-rime-ice.sh
RUN chmod 755 /tmp/install-rime-ice.sh \
 && RIME_REPO="$RIME_ICE_REPO" /tmp/install-rime-ice.sh \
 && rm -f /tmp/install-rime-ice.sh

# Fcitx5 + Rime. Kasm's Xfce session does not use systemd user services, so the
# profile and autostart entry are written explicitly.
RUN mkdir -p \
      /home/kasm-user/.config/fcitx5 \
      /home/kasm-default-profile/.config/fcitx5 \
      /home/kasm-user/.config/autostart \
      /home/kasm-default-profile/.config/autostart \
 && find /etc/xdg/autostart -maxdepth 1 -iname '*fcitx*' -delete \
 && printf '%s\n' \
      '[Groups/0]' \
      'Name=Default' \
      'Default Layout=us' \
      'DefaultIM=keyboard-us' \
      '' \
      '[Groups/0/Items/0]' \
      'Name=keyboard-us' \
      'Layout=' \
      '' \
      '[Groups/0/Items/1]' \
      'Name=rime' \
      'Layout=' \
      '' \
      '[GroupOrder]' \
      '0=Default' \
      > /home/kasm-user/.config/fcitx5/profile \
 && cp /home/kasm-user/.config/fcitx5/profile /home/kasm-default-profile/.config/fcitx5/profile \
 && printf '%s\n' \
      '[Desktop Entry]' \
      'Type=Application' \
      'Name=Fcitx 5' \
      'Exec=fcitx5 -d' \
      'X-GNOME-Autostart-enabled=true' \
      'NoDisplay=true' \
      > /home/kasm-user/.config/autostart/fcitx5.desktop \
 && cp /home/kasm-user/.config/autostart/fcitx5.desktop /home/kasm-default-profile/.config/autostart/fcitx5.desktop \
 && printf '%s\n' \
      'export GTK_IM_MODULE=fcitx' \
      'export QT_IM_MODULE=fcitx' \
      'export XMODIFIERS=@im=fcitx' \
      'export XDG_RUNTIME_DIR=/tmp/runtime-kasm' \
      'export LANG=zh_CN.UTF-8' \
      'export LANGUAGE=zh_CN:zh' \
      'export LC_ALL=zh_CN.UTF-8' \
      > /etc/profile.d/fcitx5.sh \
 && printf '%s\n' \
      'GTK_IM_MODULE=fcitx' \
      'QT_IM_MODULE=fcitx' \
      'XMODIFIERS=@im=fcitx' \
      'XDG_RUNTIME_DIR=/tmp/runtime-kasm' \
      'LANG=zh_CN.UTF-8' \
      'LANGUAGE=zh_CN:zh' \
      'LC_ALL=zh_CN.UTF-8' \
      >> /etc/environment \
 && cp /etc/profile.d/fcitx5.sh /home/kasm-user/.xprofile \
 && cp /etc/profile.d/fcitx5.sh /home/kasm-default-profile/.xprofile

# RDP: x11vnc shadows KasmVNC's X display, xrdp proxies RDP to that local VNC port.
COPY scripts/kasm-start-xrdp.sh /usr/local/bin/kasm-start-xrdp
COPY scripts/custom_startup.sh /dockerstartup/custom_startup.sh

RUN chown root:root /usr/local/bin/kasm-start-xrdp \
 && chmod 750 /usr/local/bin/kasm-start-xrdp \
 && chmod 755 /dockerstartup/custom_startup.sh \
 && printf '%s\n' \
      'kasm-user ALL=(root) NOPASSWD: /usr/local/bin/kasm-start-xrdp' \
      > /etc/sudoers.d/kasm-xrdp \
 && chmod 440 /etc/sudoers.d/kasm-xrdp \
 && visudo -cf /etc/sudoers.d/kasm-xrdp \
 && grep -q '^\[Xorg\]' /etc/xrdp/xrdp.ini \
 && sed -i '/^\[Xorg\]/,$d' /etc/xrdp/xrdp.ini \
 && printf '%s\n' \
      '' \
      '[kasm-console]' \
      'name=Kasm Desktop (shared session)' \
      'lib=libvnc.so' \
      'ip=127.0.0.1' \
      'port=5902' \
      'username=na' \
      'password=ask' \
      'delay_ms=500' \
      >> /etc/xrdp/xrdp.ini \
 && grep -q '^\[kasm-console\]' /etc/xrdp/xrdp.ini \
 && grep -q '^lib=libvnc.so' /etc/xrdp/xrdp.ini

# Optional Wine layer for the Windows Thunder portable build. The Thunder
# archive itself is supplied at runtime (e.g. mounted /mnt/Media) and is never
# baked into the public image.
COPY scripts/install-thunder-wine.sh /usr/local/bin/install-thunder-wine.sh
COPY scripts/thunder-wine-setup.desktop /opt/thunder-wine-setup.desktop
RUN if [ "$WITH_WINE" = "true" ]; then \
      dpkg --add-architecture i386 \
      && apt-get update \
      && apt-get install -y --no-install-recommends \
           wine wine32:i386 wine64 winetricks cabextract unzip xfce4-terminal \
      && rm -rf /var/lib/apt/lists/* \
      && chmod 755 /usr/local/bin/install-thunder-wine.sh \
      && install -m 0644 /opt/thunder-wine-setup.desktop /home/kasm-user/Desktop/thunder-setup.desktop \
      && install -m 0644 /opt/thunder-wine-setup.desktop /home/kasm-default-profile/Desktop/thunder-setup.desktop \
      && chmod 755 /home/kasm-user/Desktop/thunder-setup.desktop /home/kasm-default-profile/Desktop/thunder-setup.desktop; \
    fi \
 && chmod 755 /usr/local/bin/install-thunder-wine.sh

# Experimental Proton variant. Proton is still a Wine-based layer, but its
# bundled Wine/GE patches are much newer than Ubuntu 24.04's Wine 9.
COPY scripts/install-thunder-proton.sh /usr/local/bin/install-thunder-proton.sh
COPY scripts/thunder-proton-setup.desktop /opt/thunder-proton-setup.desktop
RUN if [ "$WITH_PROTON" = "true" ]; then \
      dpkg --add-architecture i386 \
      && apt-get update \
      && apt-get install -y --no-install-recommends \
           python3 curl wget tar xz-utils unzip \
           libvulkan1 libgl1 libglx-mesa0 libgnutls30t64 libasound2t64 libpulse0 \
           libdbus-1-3 libfreetype6 libx11-6 libxext6 libxrandr2 libxi6 libxcursor1 \
           libxinerama1 libxcomposite1 libxdamage1 libxfixes3 libxrender1 libxtst6 \
           libsm6 libice6 libcups2t64 libusb-1.0-0 libudev1 \
           libgstreamer1.0-0 libgstreamer-plugins-base1.0-0 \
           libgl1:i386 libglx-mesa0:i386 libegl1:i386 libgles2:i386 \
           libvulkan1:i386 mesa-vulkan-drivers:i386 libgnutls30t64:i386 \
           libasound2t64:i386 libpulse0:i386 libdbus-1-3:i386 libfreetype6:i386 \
           libx11-6:i386 libxext6:i386 libxrandr2:i386 libxi6:i386 libxcursor1:i386 \
           libxinerama1:i386 libxcomposite1:i386 libxdamage1:i386 libxfixes3:i386 \
           libxrender1:i386 libxtst6:i386 libsm6:i386 libice6:i386 libcups2t64:i386 \
           libusb-1.0-0:i386 libudev1:i386 \
           libgstreamer1.0-0:i386 libgstreamer-plugins-base1.0-0:i386 \
      && mkdir -p /opt/proton \
      && curl -fL --retry 3 --retry-delay 5 --max-time 900 \
           -o /tmp/proton.tar.gz \
           "https://github.com/GloriousEggroll/proton-ge-custom/releases/download/${PROTON_VERSION}/${PROTON_VERSION}-x86_64.tar.gz" \
      && tar -xzf /tmp/proton.tar.gz -C /opt/proton \
      && ln -sfn "/opt/proton/${PROTON_VERSION}-x86_64" /opt/proton/current \
      && rm -f /tmp/proton.tar.gz \
      && rm -rf /var/lib/apt/lists/* \
      && chmod 755 /usr/local/bin/install-thunder-proton.sh \
      && install -m 0644 /opt/thunder-proton-setup.desktop /home/kasm-user/Desktop/thunder-proton-setup.desktop \
      && install -m 0644 /opt/thunder-proton-setup.desktop /home/kasm-default-profile/Desktop/thunder-proton-setup.desktop \
      && chmod 755 /home/kasm-user/Desktop/thunder-proton-setup.desktop /home/kasm-default-profile/Desktop/thunder-proton-setup.desktop; \
    fi \
 && chmod 755 /usr/local/bin/install-thunder-proton.sh

RUN chown -R 1000:0 /home/kasm-user /home/kasm-default-profile \
 && rm -rf /var/lib/apt/lists/* /tmp/*.deb

ENV HOME=/home/kasm-user
WORKDIR /home/kasm-user
USER 1000

EXPOSE 3389 6901
