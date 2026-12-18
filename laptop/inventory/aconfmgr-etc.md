# `/etc` 迁移索引

文件来源为原机 `~/.config/aconfmgr/files/etc/`。下表路径相对于 `/etc/`。例外是 GRUB 和 Pacman：这两份配置以原机 `/etc` 为准，不用旧副本覆盖。

## 从原机 `/etc` 取用的配置

| 路径 | 新机所需配置 |
|---|---|
| `default/grub` | `GRUB_TIMEOUT=5`、`GRUB_TIMEOUT_STYLE=menu`、`GRUB_DEFAULT=0`、`GRUB_SAVEDEFAULT=true`、`GRUB_DISABLE_SUBMENU=y`、`GRUB_DISABLE_OS_PROBER=false`。`GRUB_CMDLINE_LINUX_DEFAULT="loglevel=3 quiet nowatchdog zswap.enabled=0"`。新机按自己的 ESP 和根卷生成启动配置，不复制旧 `grub.cfg`。 |
| `pacman.conf` | `ParallelDownloads = 20`、`ILoveCandy`；仓库有 `[core]`、`[extra]`、`[archlinuxcn]`、`[multilib]`、`[archcraft]`。原机仅对 `[archcraft]` 使用 `SigLevel = Optional TrustAll`，比全局的 `Required DatabaseOptional` 宽松。新机应先决定是否信任并需要该仓库。 |

## aconfmgr 副本中的配置与状态文件

| 范围 | 路径 | 配置要点 |
|---|---|---|
| Btrfs | `default/btrfsmaintenance` | `/` 与 `/home` 每周 defrag、balance，每月 scrub；此工具的定期 trim 为 `none`，不等于关闭挂载选项 `discard=async`。 |
| Btrfs 定时器 | `systemd/system/btrfs-balance.timer.d/schedule.conf`、`systemd/system/btrfs-defrag.timer.d/schedule.conf`、`systemd/system/btrfs-scrub.timer.d/schedule.conf` | 三个覆盖文件分别设置每周、每周、每月运行。 |
| 启动镜像 | `mkinitcpio.conf`、`mkinitcpio.d/linux.preset` | 显式载入 `btrfs`；使用 systemd hooks。`linux` 预设只列 `default`，输出 `/boot/initramfs-linux.img`。 |
| 交换区 | `systemd/zram-generator.conf` | `min(ram / 10, 2048)`，优先级 `100`。磁盘 swapfile 来自实际 `/etc/fstab`，不在此副本目录中。 |
| 电源与关机 | `systemd/logind.conf`、`systemd/system.conf` | `HandleLidSwitchExternalPower=ignore` 指定外接电源时的合盖策略；`DefaultTimeoutStopSec=5s` 设置系统服务默认停止超时。单个服务可覆盖该默认值。 |
| 星耀 14 音频 | `modprobe.d/hda-jack-retask.conf`、`wireplumber/wireplumber.conf.d/50-xingyao-e004-system.conf` | 旧方案副本，不恢复到 `/etc`。当前方案以[星耀 14 音频笔记](xingyao-audio-power.md)的两份用户级 WirePlumber 规则和 `0x1b` 引脚设置为准。 |
| 显存管理 | `modprobe.d/ttm.conf` | `options ttm pages_limit=6291456`。 |
| 键盘与触控板 | `keyd/default.conf`、`X11/xorg.conf.d/30-touchpad.conf` | Caps Lock 轻按为 Esc，作为修饰键时为 Ctrl；X11 的 libinput 启用轻触点击。niri 使用另一份触控板配置。 |
| 登录与 shell | `ly/save.txt`、`shells`、`zsh/zshenv` | 分别是 Ly 保存的状态、可用登录 shell 列表和全局 Zsh 入口；后者把 `ZDOTDIR` 指向 `$HOME/.config/zsh`。 |
| 语言 | `locale.conf`、`locale.gen` | `LANG=en_US.UTF-8`、`LC_TIME=C.UTF-8`；`locale.gen` 只启用了 `en_US.UTF-8 UTF-8`。 |
| 镜像与 DNS | `pacman.d/mirrorlist`、`docker/daemon.json`、`resolv.conf` | 分别记录 Pacman 镜像、Docker 的 `registry-mirrors` 和 DNS 解析配置。新机按网络环境设置 DNS，不照搬解析地址。 |
| 本地服务 | `systemd/system/flclash-helper.service`、`systemd/system/ollama.service.d/override.conf` | 前者是 FlClash 系统服务；后者设置 Ollama 的模型目录、监听、来源、GPU 后端及缓存参数。文件存在不代表服务已启动。 |

## 不由这份副本恢复的内容

- **软件包：** `00-helpers.sh` 和 `10-ignores.sh` 让 aconfmgr 忽略软件包。安装依据是[显式安装清单](packages-explicit.txt)，不包含仅作为依赖安装的包。
- **存储与启动：** 新机单独生成 `/etc/fstab`；从原机另行迁移 `/etc/snapper/configs/`。`/boot/*`、`/efi/*`、`/win-efi/*` 和 `/.snapshots/*` 不由该副本恢复。
- **身份与凭据：** 账户数据库、SSH、SSL 和 Pacman 密钥环不在恢复范围。新机使用自己的机器标识、主机密钥和密钥环。
- **应用与硬件：** `/usr/*`、`/var/*` 不在恢复范围，声卡固件等本地文件需另备。`daed/wing.db` 是应用数据库，`/etc/daed/*` 属于忽略项，不作为系统配置模板。
