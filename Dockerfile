# syntax=docker/dockerfile:1.7

ARG KASM_IMAGE=core-ubuntu-noble
ARG KASM_VERSION=1.18.0

FROM kasmweb/${KASM_IMAGE}:${KASM_VERSION}

LABEL org.opencontainers.image.title="ubuntu-desktop" \
      org.opencontainers.image.description="Ubuntu desktop with Chrome, VS Code, qBittorrent, Baidu Netdisk, Xunlei, KasmVNC and shared-session RDP" \
      org.opencontainers.image.source="https://github.com/colin-chang/ubuntu-desktop" \
      org.opencontainers.image.licenses="MIT"

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ENV DEBIAN_FRONTEND=noninteractive \
    RDP_ENABLED=true \
    XDG_RUNTIME_DIR=/tmp/runtime-kasm

ARG UBUNTU_CODENAME=noble
ARG APT_MIRROR=""
ARG CHROME_DEB_URL="https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb"
ARG VSCODE_DEB_URL="https://update.code.visualstudio.com/latest/linux-deb-x64/stable"
ARG BAIDU_VERSION=8.9.7
ARG XUNLEI_VERSION=1.0.0.5
ARG XUNLEI_SHA256=ef9e7cfe9d22c971dd7a53af350bdb16a039901a6bbfca0926fd7bf32b287978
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
      ca-certificates curl wget git fontconfig \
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
 && rm -rf /var/lib/apt/lists/*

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

# Google Chrome
RUN wget -q --timeout=60 --tries=3 -O /tmp/google-chrome.deb "$CHROME_DEB_URL" \
 && apt-get update \
 && apt-get install -y /tmp/google-chrome.deb \
 && rm -rf /tmp/google-chrome.deb /var/lib/apt/lists/* \
 && sed -i 's|^Exec=/usr/bin/google-chrome-stable|Exec=/usr/bin/google-chrome-stable --no-sandbox|' /usr/share/applications/google-chrome.desktop \
 && ln -sf /usr/share/applications/google-chrome.desktop /home/kasm-user/Desktop/google-chrome.desktop \
 && ln -sf /usr/share/applications/google-chrome.desktop /home/kasm-default-profile/Desktop/google-chrome.desktop

# Visual Studio Code (latest stable at build time)
RUN wget -q --timeout=60 --tries=3 -O /tmp/code.deb "$VSCODE_DEB_URL" \
 && apt-get update \
 && apt-get install -y /tmp/code.deb \
 && rm -rf /tmp/code.deb /var/lib/apt/lists/* \
 && CODE_DESKTOP="$(find /usr/share/applications -maxdepth 1 \( -iname '*vscode*.desktop' -o -iname 'code*.desktop' \) -print -quit)" \
 && [ -n "$CODE_DESKTOP" ] \
 && install -m 0644 "$CODE_DESKTOP" /home/kasm-user/Desktop/code.desktop \
 && install -m 0644 "$CODE_DESKTOP" /home/kasm-default-profile/Desktop/code.desktop

# Baidu Netdisk
RUN wget -q --timeout=120 --tries=3 -O /tmp/baidunetdisk.deb \
      "https://issuepcdn.baidupcs.com/issue/netdisk/LinuxGuanjia/${BAIDU_VERSION}/baidunetdisk_${BAIDU_VERSION}_amd64.deb" \
 && apt-get update \
 && apt-get install -y /tmp/baidunetdisk.deb \
 && rm -rf /tmp/baidunetdisk.deb /var/lib/apt/lists/* \
 && BAIDU_DESKTOP="$(find /usr/share/applications -maxdepth 1 -iname '*baidu*.desktop' -print -quit)" \
 && [ -n "$BAIDU_DESKTOP" ] \
 && ln -sf "$BAIDU_DESKTOP" /home/kasm-user/Desktop/baidunetdisk.desktop \
 && ln -sf "$BAIDU_DESKTOP" /home/kasm-default-profile/Desktop/baidunetdisk.desktop

# Xunlei (Kylin repository package, checksum pinned)
# Its postinst expects a desktop dir in $HOME; provide one for the build-time
# package configuration step.
RUN mkdir -p /root/Desktop /root/.config \
 && printf 'XDG_DESKTOP_DIR="$HOME/Desktop"\n' > /root/.config/user-dirs.dirs \
 && wget -q --timeout=120 --tries=3 -O /tmp/xunlei.deb \
      "https://archive2.kylinos.cn/DEB/KYLIN_DEB/pool/all/com.xunlei.download_${XUNLEI_VERSION}_amd64.deb" \
 && echo "${XUNLEI_SHA256}  /tmp/xunlei.deb" | sha256sum -c - \
 && apt-get update \
 && apt-get install -y /tmp/xunlei.deb \
 && rm -rf /tmp/xunlei.deb /var/lib/apt/lists/* /root/Desktop /root/.config/user-dirs.dirs \
 && grep -q 'thunder -start' /opt/apps/com.xunlei.download/files/start.sh \
 && sed -i 's|/opt/apps/com.xunlei.download/files/thunder -start \$1|/opt/apps/com.xunlei.download/files/thunder --no-sandbox -start "$1"|' /opt/apps/com.xunlei.download/files/start.sh \
 && XUNLEI_DESKTOP="$(find /usr/share/applications -maxdepth 1 -iname '*xunlei*.desktop' -print -quit)" \
 && [ -n "$XUNLEI_DESKTOP" ] \
 && ln -sf "$XUNLEI_DESKTOP" /home/kasm-user/Desktop/xunlei.desktop \
 && ln -sf "$XUNLEI_DESKTOP" /home/kasm-default-profile/Desktop/xunlei.desktop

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
      > /etc/profile.d/fcitx5.sh \
 && printf '%s\n' \
      'GTK_IM_MODULE=fcitx' \
      'QT_IM_MODULE=fcitx' \
      'XMODIFIERS=@im=fcitx' \
      'XDG_RUNTIME_DIR=/tmp/runtime-kasm' \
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

RUN chown -R 1000:0 /home/kasm-user /home/kasm-default-profile \
 && rm -rf /var/lib/apt/lists/* /tmp/*.deb

ENV HOME=/home/kasm-user
WORKDIR /home/kasm-user
USER 1000

EXPOSE 3389 6901
