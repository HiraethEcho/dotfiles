# 星耀 14 · Arch Linux 新机复现清单

先复现磁盘角色与挂载点，再恢复系统配置、软件包和用户会话。**本目录是配置清单，不是备份**。`~/.local/bin/` 的来源是 `~/dotfiles/`，无需另行备份。Snapper 策略需单独准备；本机的 ALC256 外放修正不需要旧的自定义音频固件。

## 1. 启动与磁盘

参考硬件：机械革命 XINGYAO Series，固件 1.06，AMD Ryzen AI 9 H 365（10 核 20 线程），约 30 GiB 可用物理内存，Radeon 880M（`amdgpu`），Intel AX210（`iwlwifi`）。其他机型不必复刻设备名、显卡参数或声卡补丁。

| GPT 磁盘 | 原机分区布局 | Linux 挂载 |
|---|---|---|
| Arch 盘：Samsung PM9C1b 256 GB | p1：488 MiB FAT32 ESP；p2：206 GiB Btrfs，卷标 `arch`；p3：32 GiB，类型 `OpenBSD data` | p1 → `/efi`；p2 → 下表各子卷。p3 不挂载，不作 swap |
| Windows / 数据盘：YMTC PC41Q-1TB-B 1 TB | p1：100 MiB FAT32 ESP；p2：16 MiB MSR；p3：64 GiB NTFS `Windows`；p4：32 GiB NTFS；p5：344.9 GiB NTFS `DATA`；p6：900 MiB Windows 恢复分区；p7：512 GiB ext4 `EXTRA` | p1 → `/win-efi`；p5 → `/mnt/share`（`ntfs3`）；p7 → `/mnt/extra`（`noatime`）。其余不挂载 |

保留已有 Windows 分区。新机的 `/etc/fstab` 使用**目标分区自己的 UUID**，不照抄原机 UUID 或 NVMe 编号。`/mnt/share` 原机选项为 `uid=1000,gid=1000,umask=0000,nofail,prealloc,force`。按新用户调整 UID/GID；`umask=0000` 放宽本机访问权限，`force` 允许尝试挂载带脏标记的卷，不应无条件沿用。

**启动链：** UEFI 优先启动 Arch 的 `\EFI\arch\grubx64.efi`，保留 Windows Boot Manager。`/boot` 在根子卷内，不是 ESP。使用 `linux`、`amd-ucode`、GRUB 和 mkinitcpio；内核根子卷参数为 `rootflags=subvol=@`。GRUB 附加参数和 initramfs 配置见 [系统配置索引](inventory/aconfmgr-etc.md)。

## 2. Btrfs、快照与交换区

Arch 盘使用单设备 Btrfs：数据 `single`，元数据和系统块 `DUP`。所有挂载点共用空间。`/etc/fstab` 的共同选项为 `rw,noatime,compress=zstd:3,ssd,discard=async,space_cache=v2`，每项另加 `subvol=/子卷名`。

| 子卷 | 挂载点 | 目录的数据 CoW 策略 |
|---|---|---|
| `@` | `/` | 默认开启 |
| `@home` | `/home` | 默认开启；`/home/revo` 另建嵌套子卷，也开启 CoW |
| `@snapshots` | `/.snapshots` | 默认开启 |
| `@opt` | `/opt` | `+C` |
| `@cache` | `/var/cache` | `+C` |
| `@log` | `/var/log` | `+C` |
| `@tmp` | `/tmp` | `+C`；不用 tmpfs |
| `@swap` | `/swap` | `+C` |
| `@containers` | `/var/lib/containers` | `+C` |
| `@docker` | `/var/lib/docker` | 原机属性未确认，不按 `@containers` 推定 |
| `@ollama` | `/var/lib/ollama` | `+C` |

`+C` 表示新建文件默认关闭数据写时复制，也不做透明压缩。复现时先给对应的**空目录**设置 `+C`，再迁入文件；给已有目录加标志不会追溯更改旧文件。不要为整个根卷设置 `nodatacow`。

**快照：** Snapper 配置 `root` 管理 `/`，配置 `revo` 管理 `/home/revo`。分别迁移 `/etc/snapper/configs/root` 和 `/etc/snapper/configs/revo` 以保留原策略。根快照不递归包含独立子卷，也不覆盖另一块盘。启用 `snapper-boot.timer`、`snapper-timeline.timer`、`snapper-cleanup.timer`。Btrfs 维护范围是 `/` 和 `/home`：每周 balance 与 defrag，每月 scrub。

| 交换区 | 复现配置 |
|---|---|
| 优先：`/dev/zram0` | `/etc/systemd/zram-generator.conf` 的 `[zram0]`：`zram-size = min(ram / 10, 2048)`、`swap-priority = 100`。原机大小 2 GiB，压缩算法 `zstd` |
| 后备：`/swap/swapfile` | 在 `@swap` 上新建 4 GiB 的 Btrfs 兼容交换文件，不从旧盘复制。fstab 条目：`/swap/swapfile none swap defaults 0 0`。原机优先级 -1 |

`vm.swappiness=60`，`vm.page-cluster=3`。`zswap.enabled=0` 关闭 zswap，不影响 zram。此方案不含已验证的休眠恢复配置。

## 3. 软件包与系统设置

**安装以 [212 个显式安装包](inventory/packages-explicit.txt) 为准。** 第一列是包名，第二列是原机版本。让包管理器解析依赖，不要把[全部 1200 个包](inventory/packages.txt)都标为显式安装。Arch 是滚动发行版，版本号是兼容性参考，不是单包降级要求。[31 个同步库外包](inventory/packages-foreign.txt)需另行确认来源，不等同于全部来自 AUR。

常用组合：foot / Kitty、tmux、Neovim / Neovide、Git / Lazygit；Brave Origin、Obsidian、Zotero、ONLYOFFICE、Typst / TeX Live；MPD / rmpc、mpv；Docker / Podman、Ollama Vulkan。dwm 的包名是 `suckmore`。

系统配置以 [aconfmgr 的 `/etc` 迁移索引](inventory/aconfmgr-etc.md) 为准。原机主机名 `ArchRevo`，时区 `Asia/Shanghai`，`LANG=en_US.UTF-8`，`LC_TIME=C.UTF-8`。电源管理使用 `power-profiles-daemon`，原机选择 `power-saver`。`revo` 属于 `wheel`、`seat`、`video`、`render`、`docker`、`gamemode`；只授予新用户实际需要的权限，尤其是 `docker` 组。

## 4. 登录、桌面与 shell

默认目标为 `graphical.target`。登录管理器是 **Ly**（`ly@tty1.service`，配置 `/etc/ly/config.ini`），默认使用 **niri / Wayland + Noctalia**。dwm 和 Openbox 是可选的 X11 会话。

| 目标 | 配置位置或来源 | 要复现的行为 |
|---|---|---|
| niri 输入与显示 | `~/.config/niri/config.kdl` | 触控板轻触点击、双指滚动。内屏 `eDP-1`：2880×1800、120 Hz、缩放 1.5；右侧 `DP-2`：1920×1080、60 Hz、缩放 1；`HDMI-A-1` 也配置为 1080p60。`home/info/term/apps` 工作区指向 `DP-2`。新机按实际输出名适配 |
| Wayland 桌面 | `~/.config/niri/noctalia-start.kdl`、`~/.config/noctalia/`、Fcitx5 与 Rime 用户配置 | niri 引入 Noctalia，启动 `xwayland-satellite`、Fcitx5、`foot -s` 和 `wl-paste --watch cliphist store`。输入方案为 Rime / 雾凇拼音；`XDG_CURRENT_DESKTOP=GNOME;niri` 不代表使用 GNOME Shell |
| niri 快捷键 | 主 KDL、引入的 KDL 及对应用户脚本 | `Alt+Return` → footclient，`Super+Return` → Kitty，`Super+E` → PCManFM。主文件和 Noctalia 都定义了 `Super+A` 及部分音量、亮度键。触控板快捷键依赖 `~/dotfiles/niri/.local/bin/niri-toggle-touchpad` |
| dwm / X11 | `~/.config/dwm/autostart.sh`、`~/.config/dwm/keys`；`status2d.md` 仅是说明 | 启动 Fcitx5、Dunst、xbindkeys、壁纸脚本和 MATE polkit；`pamixer -m` 将输出静音。`Super+E` 指向 Nautilus：需提供该程序或改绑 PCManFM。Picom 如需自启动，应仅用于 X11 |
| Zsh | `/etc/zsh/zshenv`、`~/.config/zsh/` | 登录 shell 为 `/usr/bin/zsh`；全局入口设置 `ZDOTDIR="$HOME/.config/zsh"`。迁移 `.zshenv`、`.zprofile`、`.zshrc` 及同目录模块。启用 fzf-tab、fast-syntax-highlighting、autosuggestions 和 Starship |

**用户脚本来源：** `~/dotfiles/` 的多个模块共同提供 `~/.local/bin/`，不只来自 `bin/` 模块。`niri/.local/bin/` 提供 `niri-scratchpad` 和 `niri-toggle-touchpad`；`rofi/.local/bin/` 提供 `rofi_allapps`；`X11/.local/bin/` 提供 dwm 使用的 `toggletouchpad`。新机按模块恢复到用户家目录，并将 `~/.local/bin` 加入 `PATH`。

## 5. 服务与星耀 14 专用配置

[扬声器和有线耳机手动切换](inventory/xingyao-audio.md)（当前方案）记录 ACP 双声道路由、Noctalia 虚拟输出、Wiremix 快捷键和新机复现步骤。[方案对照与试验记录](inventory/xingyao-audio.md#方案对照与试验记录)涵盖插孔检测、UCM、Everything 和四声道分流。

[星耀 14 板载音频与性能模式](inventory/xingyao-audio-power.md)：旧版原始 HDA 配置、麦克风排查、`Fn+X` 硬件切档与 niri 通知的复现配置。

[系统启用项](inventory/system-units.txt)和[用户启用项](inventory/user-units.txt)分开保存。清单描述原机配置，不是批量启用脚本。用户服务从 `~/.config/systemd/user/` 迁移；若用户名不同，重新建立启用链接，不照搬指向 `/home/revo` 的绝对链接。

| 范围 | 复现条件 |
|---|---|
| 网络与外围设备 | `iwd` 负责 Wi-Fi，`dhcpcd` 分配地址。蓝牙用 `bluetooth`，打印用 CUPS，时间同步用 `systemd-timesyncd`。原机启用 `sshd`；新机仅在需要远程登录时开放 |
| 音频 | 用户级 PipeWire、pipewire-pulse、WirePlumber，使用原始 HDA 输出（`On`）。用户规则只禁止板载播放节点空闲挂起；虚拟滤镜链不是外放修复的前提。 |
| 星耀 14 声卡与热键 | ALC256 的第二组扬声器需将 `0x1b` 设为输出并解除静音；目前为临时修正，见上方机型笔记。`mechrevo-hotkey-osd.service` 调用 `~/.local/bin/mechrevo-hotkey-monitor.sh`。 |
| 代理与音乐 | 用户代理为 `clashtui_mihomo.service`。独立的系统级 `flclash-helper.service` 需要 `/usr/lib/flclash/FlClashHelperService`，不使用 FlClash 时无需启用。原机系统和用户两级都启用了 MPD；不要让两个实例争用同一端口或音频设备 |
| 快照启动菜单 | `grub-btrfsd.service` 监视 `/.snapshots`。要复现自动更新 GRUB 快照菜单的功能，需另装 `inotify-tools` 提供 `inotifywait`；Snapper 创建快照本身不依赖这个守护进程 |
