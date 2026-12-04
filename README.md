# ubuntu-desktop

基于 [KasmWeb](https://www.kasmweb.com/) 的 Ubuntu 24.04 桌面容器，带 Microsoft Edge、qBittorrent、百度网盘，另有可选的 Windows 迅雷 Wine 变体。支持两种访问方式：

- **Web**：KasmVNC，浏览器打开 `https://host:6901`
- **RDP**：Windows 远程桌面 / Remmina / Microsoft Remote Desktop 连接 `host:3389`

RDP 和 Web 看到的是**同一个 Xfce 桌面**，不是两个独立会话。实现方式是 `x11vnc` 镜像 KasmVNC 的 X display，`xrdp` 再把 RDP 代理到本地 x11vnc。

## 特性

- Ubuntu 24.04 (Noble) + Kasm Workspaces 1.18
- Microsoft Edge（Chromium，构建时安装）
- qBittorrent（Ubuntu 官方源）
- 百度网盘 8.9.7
- 可选的 Windows 迅雷 12 Wine 变体（运行时挂载绿色版，不进入主镜像）
- 系统默认中文 `zh_CN.UTF-8`，Xfce/Edge/终端中文界面
- LXGW WenKai（霞鹜文楷）字体，Fcitx 5 + Rime（雾凇拼音 rime-ice）
- KasmVNC Web 访问 + 共享桌面 RDP
- amd64 镜像

## 快速启动

```bash
docker run -d \
  --name ubuntu-desktop \
  --shm-size=512m \
  -p 6901:6901 \
  -p 3389:3389 \
  -e VNC_PW=changeme \
  -e RDP_PASSWORD=changeme \
  --restart unless-stopped \
  ghcr.io/include-h/ubuntu-desktop:latest
```

或者使用 Compose：

```bash
cp .env.example .env
# 修改 .env 里的密码
docker compose up -d --build
```

访问方式：

| 方式 | 地址 | 用户名 | 密码 |
| --- | --- | --- | --- |
| Web | `https://host:6901` | `kasm_user` | `VNC_PW` |
| RDP | `host:3389` | 任意（建议 `kasm_user`） | `RDP_PASSWORD`，未设置时用 `VNC_PW` |

> Web 使用自签名证书，浏览器会提示不安全，确认继续即可。
>
> RDP 用户名不会被 Linux PAM 校验；真正校验的是 x11vnc 的 VNC 密码。VNC 认证只使用密码的**前 8 个字符**，建议 `RDP_PASSWORD` 直接设成 8 位。

## RDP 和 Web 是同一个桌面

```
KasmVNC  -> X display :1 -> Xfce 桌面
x11vnc   -> 镜像 :1，监听 127.0.0.1:5902
xrdp     -> 监听 0.0.0.0:3389，代理到 127.0.0.1:5902
```

所以：

- RDP 连上后看到的就是网页里的桌面，窗口、文件、正在运行的程序都一致。
- RDP 和 Web 可以同时连接；但两边同时操作时会争抢鼠标键盘，建议同一时间只用一个。
- 这是 **RDP → VNC 代理**，不是原生 xrdp Xorg 会话；局域网体验良好，广域网建议直接用 KasmVNC。
- RDP 分辨率跟随 `VNC_RESOLUTION`，不能像原生 xrdp 会话那样为每个 RDP 客户端单独设置分辨率。
- RDP 剪贴板暂未打通（x11vnc 使用 `-nosel` 避免干扰 KasmVNC 的剪贴板）；网页端剪贴板正常。
- RDP 音频暂未转发；网页端音频由 KasmVNC 提供，但也受 standalone 模式限制。

## 端口

| 端口 | 用途 |
| --- | --- |
| `6901` | KasmVNC Web（HTTPS） |
| `3389` | RDP |

如果宿主机 3389 已被占用（例如 Kasm Workspaces 的 RDP Gateway），改映射即可：

```bash
-p 13389:3389
```

## 数据持久化

建议只挂载下载目录：

```bash
mkdir -p downloads
sudo chown 1000:1000 downloads
```

```yaml
volumes:
  - ./downloads:/home/kasm-user/Downloads
```

Edge 的 profile（书签、登录、扩展、历史）在：

```text
/home/kasm-user/.config/microsoft-edge
```

需要持久化时单独挂：

```bash
mkdir -p edge-profile
sudo chown 1000:1000 edge-profile
```

```yaml
volumes:
  - ./edge-profile:/home/kasm-user/.config/microsoft-edge
```

Edge 在 Ubuntu 24.04 上对**全新 profile** 首次启动有一个已知崩溃（`SIGTRAP` / `trap int3`，`msedge_crashpad_handler: --database is required`）。镜像在构建时先用 Edge 144 初始化 profile，再升级到当前 stable；启动脚本也会把默认 profile 复制到空的用户目录。如果自己挂载一个空目录到 `microsoft-edge`，这个空目录会覆盖镜像里的 profile，建议先不挂，启动一次后再持久化。

不要把空的 `./data:/home/kasm-user` 直接挂进去，否则镜像里的桌面快捷方式和默认配置会被空目录覆盖。确实需要持久化整个 home 时，可以先启动一次让 Kasm 复制默认 profile，再挂载；或者手动把 `/home/kasm-default-profile` 的内容复制进去。

Wine 迅雷的 prefix 在 `~/.wine-thunder`，Proton 变体的 prefix 在 `~/.proton-thunder`；如果希望设置也持久化，可以额外挂这些目录（Thunder 自身的 `Profiles` 通常跟解压目录走）。

## 构建

```bash
docker build -t ghcr.io/include-h/ubuntu-desktop:local .

# 国内网络可换阿里云源
docker build \
  --build-arg APT_MIRROR=mirrors.aliyun.com \
  -t ghcr.io/include-h/ubuntu-desktop:local .

# Wine 变体（包含 Windows 迅雷安装器，不包含 Thunder.zip）
docker build \
  --build-arg WITH_WINE=true \
  -t ghcr.io/include-h/ubuntu-desktop:wine .

# Proton 实验变体（GE-Proton 11）
docker build \
  --build-arg WITH_PROTON=true \
  -t ghcr.io/include-h/ubuntu-desktop:proton .

# 下载 GitHub（字体/雾凇）需要代理时（替换成你的代理地址）
docker build \
  --build-arg HTTP_PROXY=http://192.168.1.253:7890 \
  --build-arg HTTPS_PROXY=http://192.168.1.253:7890 \
  -t ghcr.io/include-h/ubuntu-desktop:local .
```

常用构建参数：

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `KASM_IMAGE` | `core-ubuntu-noble` | Kasm 基础镜像名 |
| `KASM_VERSION` | `1.18.0` | Kasm 版本 |
| `UBUNTU_CODENAME` | `noble` | 与基础镜像一致；jammy 回退时设为 `jammy` |
| `APT_MIRROR` | 空 | 例如 `mirrors.aliyun.com` |
| `BAIDU_VERSION` | `8.9.7` | 百度网盘版本 |
| `EDGE_BOOTSTRAP_VERSION` | `144.0.3719.115` | 用于初始化 Edge profile 的旧版 Edge |
| `WITH_WINE` | `false` | 构建 Wine 变体时设为 `true` |
| `WITH_PROTON` | `false` | 构建 Proton 实验变体时设为 `true` |
| `PROTON_VERSION` | `GE-Proton11-12` | GE-Proton 版本 |
| `LXGW_VERSION` | `1.530` | 霞鹜文楷版本 |
| `RIME_ICE_REPO` | GitHub 官方仓库 | 雾凇拼音仓库地址，可换镜像 |

`LXGW_*_SHA256` 是固定校验和；升级字体版本时需要同步更新。

Jammy 回退示例：

```bash
docker build \
  --build-arg KASM_IMAGE=core-ubuntu-jammy \
  --build-arg UBUNTU_CODENAME=jammy \
  --build-arg KASM_VERSION=1.18.0 \
  -t ghcr.io/include-h/ubuntu-desktop:jammy .
```

## 发布

GitHub Actions 在 `main` 分支和 `v*` tag 上构建并推送 GHCR：

- `ghcr.io/include-h/ubuntu-desktop:latest`
- `ghcr.io/include-h/ubuntu-desktop:noble`
- `ghcr.io/include-h/ubuntu-desktop:wine`（Wine + Windows 迅雷安装器）
- `ghcr.io/include-h/ubuntu-desktop:proton`（GE-Proton 实验变体）
- `ghcr.io/include-h/ubuntu-desktop:sha-*`
- tag 推送时追加版本标签

使用仓库自带的 `GITHUB_TOKEN`，不需要额外配置 Secrets。首次推送后，如果希望匿名 `docker pull`，到仓库的 Packages 页面把 GHCR 包可见性改成 public。

## 环境变量

| 变量 | 默认值 | 说明 |
| --- | --- | --- |
| `VNC_PW` | Kasm 默认值 | Web 登录密码，也是 RDP 密码的 fallback |
| `RDP_PASSWORD` | 空 | RDP/VNC 密码；建议 8 位 |
| `RDP_ENABLED` | `true` | 设为 `false` 关闭 x11vnc/xrdp |
| `VNC_RESOLUTION` | `1280x720` | 共享桌面分辨率，RDP 跟随该值 |

## 字体与中文输入法

镜像默认使用 **LXGW WenKai（霞鹜文楷）**，通过 fontconfig 设为 `sans-serif`/`serif` 的首选字体，Xfce 的界面字体也会在启动时切换到它。

中文输入法使用 **Fcitx 5 + Rime（雾凇拼音 rime-ice）**：

- 按 `Ctrl + Space` 切换中英文。
- 如果输入法没有启动，在终端执行 `fcitx5 -d`，或注销重新登录。
- Fcitx5 配置工具：`fcitx5-configtool`。
- Rime 用户目录：`~/.local/share/fcitx5/rime/`
- 已写入 `rime_ice.custom.yaml`，默认只开启平翘舌模糊音：
  - `zi` 可以打「字/紫/只/知」
  - `zhang` 可以打「张/脏/藏」
- 方案选单已收缩为只保留雾凇拼音，`default.custom.yaml` 里可以改回来。

词库在构建时已经预编译（`rime_ice.table.bin`），首次登录一般不需要再等 1~3 分钟。如果想更新雾凇词库，重新构建镜像即可。

系统语言默认是 `zh_CN.UTF-8`，`LANG` / `LANGUAGE` / `LC_ALL` 都已在镜像里设置。个别应用如果仍显示英文，检查它自己的语言设置或重新登录桌面。

## Windows 迅雷（Wine / Proton 变体）

主镜像不再安装 Linux 迅雷。需要 Windows 迅雷时用 `wine` 或实验性的 `proton` 标签：

```bash
docker pull ghcr.io/include-h/ubuntu-desktop:wine

docker run -d \
  --name ubuntu-desktop-wine \
  --shm-size=512m \
  --restart unless-stopped \
  -p 6902:6901 -p 3390:3389 \
  -e VNC_PW=changeme \
  -e RDP_PASSWORD=changeme \
  -v /mnt/Media:/mnt/Media:ro \
  ghcr.io/include-h/ubuntu-desktop:wine
```

也可以把 `Thunder.zip` 放进下载目录，再挂载：

```bash
-v /mnt/Pool_16TB_Z2/Docker_Crucial/Ubuntu:/home/kasm-user/Downloads
```

使用步骤：

1. 进入桌面，双击 **Setup Windows Thunder (Wine)**。
2. 脚本会自动查找 `Thunder.zip`，解压到 `~/Downloads/Thunder`，初始化 32 位 Wine prefix，创建 `Thunder (Wine)` 桌面图标。
3. 双击 **Thunder (Wine)** 启动。

不要运行 `!)绿化.cmd`：它是 Windows 绿色版的注册表/hosts 辅助脚本，Wine 下不需要，部分操作还会失败。

说明：

- 镜像不包含 `Thunder.zip`，也不会把里面的 `Profiles`/下载记录打进公开镜像。
- Wine 版本来自 Ubuntu 24.04 仓库（Wine 9）。如果 Thunder 12 启动失败，可以再换 WineHQ 10/11。
- Wine 下 Electron + `XDASKernel` 仍可能吃 CPU，尤其在 4c8t 机器上；先试再决定是否长期使用。

### Proton 实验变体

`proton` 标签用 GE-Proton 11 代替 Ubuntu Wine 9。Proton 仍然是 Wine 内核，不是原生移植，但 Wine 树更新、带更多游戏/反作弊兼容补丁，值得单独试一次。

```bash
docker pull ghcr.io/include-h/ubuntu-desktop:proton

docker run -d \
  --name ubuntu-desktop-proton \
  --shm-size=512m \
  --restart unless-stopped \
  -p 6903:6901 -p 3391:3389 \
  -e VNC_PW=changeme \
  -e RDP_PASSWORD=changeme \
  -v /mnt/Media:/mnt/Media:ro \
  ghcr.io/include-h/ubuntu-desktop:proton
```

使用步骤：

1. 进入桌面，双击 **Setup Windows Thunder (Proton)**。
2. 脚本会查找 `Thunder.zip`，解压到 `~/Downloads/Thunder`，创建 Proton prefix 和 `Thunder (Proton)` 桌面图标。
3. 双击 **Thunder (Proton)** 启动；首次启动会初始化 prefix，比较慢。

Proton 的 prefix 在 `~/.proton-thunder`。如果 `XDASKernel` 仍然报 `c0000005`，说明这个 Windows 迅雷版本不适合兼容层，建议改用 `cnk3x/xunlei` NAS Docker；如果只是 `proton run` 在容器里报 pressure-vessel/namespace 错误，安装器会自动回退到 Proton 自带的 `wine` 可执行文件。

## 安全提示

- 务必修改 `VNC_PW` / `RDP_PASSWORD`。
- **不要**把 3389 直接暴露到公网。RDP 只建议在局域网、VPN、Tailscale/WireGuard 或防火墙白名单后使用。
- Edge 和百度网盘以 `--no-sandbox` 运行，这是该容器环境下的妥协；不要把该桌面当作浏览不可信网站的安全沙箱。
- Edge 使用 `--password-store=basic` 避免弹 gnome-keyring“密钥串”；这也意味着保存的密码不是系统 keyring 加密的，不要在共享桌面里保存敏感密码。
- RDP 默认使用自签名证书，Windows 会提示证书不受信任。
- 百度网盘和 Windows 迅雷是第三方专有软件，使用前请自行确认许可和隐私策略；Wine 变体不包含 Thunder.zip。

## 故障排查

```bash
# 容器日志
docker logs -f ubuntu-desktop

# RDP 启动日志
docker exec ubuntu-desktop cat /tmp/kasm-rdp.log
docker exec ubuntu-desktop cat /tmp/kasm-rdp-root.log

# 检查进程和端口
docker exec ubuntu-desktop pgrep -a x11vnc
docker exec ubuntu-desktop pgrep -a xrdp
docker exec ubuntu-desktop ss -lntp | grep -E '3389|5902|6901'
```

常见问题：

- **Edge 图标提示“未信任”**：在桌面终端执行 `chmod +x ~/Desktop/microsoft-edge.desktop`，然后右键图标选 **Allow Launching / 允许启动**。
- **Edge 启动即崩溃，终端出现 `trap int3` 或 `msedge_crashpad_handler: --database is required`**：这是 Edge 在 Ubuntu 24.04 全新 profile 的已知问题。先试：
  ```bash
  mkdir -p ~/.config/microsoft-edge "$HOME/.cache/microsoft-edge"
  /usr/bin/microsoft-edge-stable --no-sandbox --disable-gpu --disable-dev-shm-usage \
    --disable-breakpad --password-store=basic --lang=zh-CN
  ```
  如果仍然崩溃，删除空的 `~/.config/microsoft-edge` 后重新登录桌面，让启动脚本从 `/home/kasm-default-profile` 复制预生成的 profile。
- **RDP 能连上但黑屏**：x11vnc 没有附着到 `:1`。看 `/tmp/kasm-rdp.log` 和 `~/.x11vnc/x11vnc.log`；确认 KasmVNC 正常启动。
- **RDP 密码错误**：VNC 认证只取前 8 位；把 `RDP_PASSWORD` 改成 8 位再试。
- **3389 被占用**：改宿主机映射端口，例如 `-p 13389:3389`。
- **Windows 提示 NLA / CredSSP**：在 `.rdp` 文件里加一行 `enablecredsspsupport:i:0`，或改用 Remmina / FreeRDP 连接。
- **网页打不开 / 日志出现 `non-SSL connection disallowed`**：必须用 `https://host:6901`，不要用 `http://`；KasmVNC 会拒绝非 SSL 的 WebSocket。
- **容器自己退出**：先看 `docker inspect ubuntu-desktop --format '{{.State.ExitCode}} {{.State.OOMKilled}} {{.State.FinishedAt}}'` 和完整 `docker logs`。建议启动时加 `--restart unless-stopped`；如果日志停在 KasmVNC 的 HTTP 连接错误，先改用 HTTPS。
- **RDP 重启后不通**：容器 stop/start 后 `/run/xrdp` 可能留下旧 PID；当前镜像启动时会清理并自动重拉 xrdp，若仍失败看 `/tmp/kasm-rdp-root.log`。
- **`PC/SC daemon Failed` 循环**：这是 Kasm 基础镜像里 pcscd 的已知 supervisor 问题，不影响桌面；本镜像已设置 `KASM_SVC_SMARTCARD=0` 和 `KASM_SVC_GAMEPAD=0` 关闭不需要的智能卡/手柄服务。
- **中文显示方块**：确认 `LXGW WenKai` 已安装（`fc-list | grep -i wenkai`）；重新打开应用。
- **Rime 没有候选**：检查 `~/.local/share/fcitx5/rime/build/` 是否有 `rime_ice.*.bin`；执行 `fcitx5-remote -r`，或 `fcitx5-diagnose` 看日志。
- **输入法切不出来**：确认 `fcitx5` 进程在跑；必要时执行 `im-config -n fcitx5` 后注销重登。

## 致谢

- 原始项目：[colin-chang/ubuntu-desktop](https://github.com/colin-chang/ubuntu-desktop)
- 基础镜像：[KasmWeb](https://www.kasmweb.com/)
- RDP 共享桌面方案：x11vnc + xrdp `libvnc.so`
- 字体：[LXGW WenKai](https://github.com/lxgw/LxgwWenKai)（SIL OFL 1.1）
- 输入法：[Rime](https://rime.im/) / [rime-ice](https://github.com/iDvel/rime-ice)（GPL-3.0）

## License

MIT
