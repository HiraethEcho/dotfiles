# 星耀 14 · ACP 双声道手动切换与历史音频方案

## 日常使用

在 Noctalia 的 Output 中选 **Headphones** 或 **Speakers**。Wiremix 用 `wiremix -v output`，按 j/k 选中设备，按 **d** 设为默认。虚拟设备显示 No route selected 属正常现象，实际端口由底层 ACP 管理。插拔仍需手动选择。两路共享一个物理输出，切换是全局的，先暂停私密内容再切换。

- [WirePlumber 声卡规则](../tools/51-xingyao.conf)启用 ACP、关闭 UCM。[Xingyao Stereo](../tools/acp/profile-sets/xingyao.conf) 保留双声道 PCM 和 Realtek 麦克风。
- [PipeWire 双声道回环](../tools/60-xingyao-sinks.conf)把两个虚拟 Sink 的 FL/FR 接到底层同一对声道。无需独立 pw-loopback 进程。
- [WirePlumber 组件](../tools/60-xingyao-switch.conf)将底层节点标为 Audio/Sink/Internal，并加载 [Lua 规则](../tools/xingyao-switch.lua)。默认 Sink 变化或声卡恢复时按名称匹配 ACP Route，选择其他设备时不修改板载路由。

| 默认 Sink | ACP 端口 | 主扬声器、低音 | 3.5 mm 耳机 |
|---|---|---|---|
| xingyao.speakers | [xingyao-speakers](../tools/acp/paths/xingyao-speakers.conf) | 开 | 关 |
| xingyao.headphones | [xingyao-headphones](../tools/acp/paths/xingyao-headphones.conf) | 关 | 开 |

本机实测 Wiremix 的 d 键、静音流、硬件开关及音频服务重启。Noctalia 界面与实际听感待验。两条硬件路由音量均设为 50%，虚拟耳机 60%、扬声器 30%，两级音量叠加。初次迁移时保留了耳机静音，Wiremix 按 m 解除。若虚拟设备已解除静音仍无声，用 `wpctl status -n` 查看物理 analog-stereo 节点的音量和静音状态。先调低音量再试听。

## 同型号新机复现（Arch Linux）

把整个 laptop 目录复制到 `~/dotfiles/laptop`，保留脚本执行权限。下列步骤根据原机配置整理，尚未在另一台机器上验证。日常切换无需 polkit。下方列出音频依赖和硬件检查工具。

```sh
pacman -Q alsa-tools alsa-utils pipewire pipewire-audio pipewire-pulse wireplumber libpulse pciutils
cat /sys/class/dmi/id/board_name
cat /proc/asound/cards
grep -E 'Codec:|Vendor Id:|Subsystem Id:' /proc/asound/card*/codec*
lspci -nn | grep -i audio
```

原机为 P916F-STX、ALC256、0x10ec0256、0x1d05e004，PCI 为 0000:c2:00.6，ALSA 为 Generic_1、card1、codec#0。地址变化时核对规则中的 PCI 地址、ACP 配置中的设备号及硬件引脚。主板、子系统或接线不同时停在这里，不要套用引脚配置。

### 1. 启动时识别低音扬声器

原机用 alsa-tools 的 hdajackretask 生成了 [modprobe 参数](hda/hda-jack-retask.conf) 和 [HDA 文本补丁](hda/hda-jack-retask.fw)。后者记录全部引脚，原机与初始值相比只有 0x1b 从 0x411111f0 变为 0x90170151。这个值对应 Internal、Internal、Speaker、Other Analog、Unknown、Not present、组 5、Center/LFE。早期试验用的是组 2。

新机优先用 hdajackretask 选择 Realtek ALC256，勾选 Show unconnected pins 和 Advanced override，只覆盖 0x1b。先 Apply now 验证，再 Install boot override 并重启。也可在确认原始引脚完全匹配后直接还原这两个文件，二选一。下方命令遇到现有文件即停止，先检查是否已有其他 patch 参数。

```sh
cd ~/dotfiles/laptop/inventory/hda
grep -R 'snd[-_]hda[-_]intel.*patch=' /etc/modprobe.d
diff -u /sys/class/sound/hwC1D0/init_pin_configs <(sed -n '/^\[pincfg\]/,$p' hda-jack-retask.fw | tail -n +2)
# 预期只有 0x1b 一行改变。确认后执行：
test ! -e /etc/modprobe.d/hda-jack-retask.conf &&
  test ! -e /usr/lib/firmware/hda-jack-retask.fw &&
  sudo install -Dm644 hda-jack-retask.fw /usr/lib/firmware/hda-jack-retask.fw &&
  sudo install -Dm644 hda-jack-retask.conf /etc/modprobe.d/hda-jack-retask.conf
```

若声卡驱动在 initramfs 中提前加载，确保镜像同时包含上述两个文件，再用 `sudo mkinitcpio -P` 重建。重启后确认：

```sh
grep '^0x1b ' /sys/class/sound/hwC1D0/user_pin_configs  # 0x1b 0x90170151
amixer -c Generic_1 scontrols  # Speaker、Bass Speaker、Headphone
```

### 2. 安装用户配置

以下用于新装。若已有同名文件先核对。旧 xingyao-output、xingyao-split 服务及自定义 UCM 覆盖需停用，避免同时操作硬件开关。

```sh
cd ~/dotfiles/laptop/tools
mkdir -p ~/.config/wireplumber/wireplumber.conf.d ~/.config/alsa-card-profile/mixer/{profile-sets,paths}
ln -s "$PWD"/acp/profile-sets/xingyao.conf ~/.config/alsa-card-profile/mixer/profile-sets/
ln -s "$PWD"/acp/paths/xingyao-*.conf ~/.config/alsa-card-profile/mixer/paths/
ln -s "$PWD/51-xingyao.conf" ~/.config/wireplumber/wireplumber.conf.d/
mkdir -p ~/.config/pipewire/pipewire.conf.d ~/.local/share/wireplumber/scripts
ln -s "$PWD/60-xingyao-sinks.conf" ~/.config/pipewire/pipewire.conf.d/
ln -s "$PWD/60-xingyao-switch.conf" ~/.config/wireplumber/wireplumber.conf.d/
ln -s "$PWD/xingyao-switch.lua" ~/.local/share/wireplumber/scripts/
systemctl --user restart pipewire pipewire-pulse wireplumber
sleep 2
pactl list short sinks
pw-link -l | grep xingyao
```

回退到单 Sink ACP：移走以上两个 60-*.conf 链接和 xingyao-switch.lua 链接，重启上述三个服务。Wiremix 选中板载设备后用 c 展开端口，Enter 确认。重启可能中断蓝牙，检查 A2DP 是否恢复。

## 方案对照与试验记录

以下记录用于理解选型和排查旧配置。日常使用沿用本文开头的双声道方案。历史方案的命令和配置不要叠加到当前配置中。

| 想解决的问题 | 方案 | 原机结果 |
|---|---|---|
| 恢复低音扬声器 | 临时写 HDA 寄存器 | 听感改善，重新初始化后可能丢失 |
| 让内核管理两组扬声器 | hdajackretask 启动覆盖 | 已采用，ALSA 出现 Bass Speaker 开关 |
| 插拔自动切换 | 原厂 HiFi + JackControl | Linux 下没有检测到插拔 |
| 在 Wiremix 的 Configuration 手动选择 | 自定义 UCM HiFi | 可用，需维护 UCM 配置 |
| 两边播放同一份音乐 | 自定义 UCM Both | 两组输出均开启，共用音量 |
| 给应用提供名称固定的输出 | Everything | 可以跟随 HiFi 切换，不能分开送音 |
| 两个应用分别送往外放和耳机 | 四声道分流 | 试验成功，依赖额外进程和引脚改线，已停用 |
| 在外放与耳机之间二选一 | 原始双声道 + audio-output | 已停用，曾使用命令行直接切换，后来增加两个虚拟入口和默认设备监听服务 |
| 在 Wiremix 选择板载 Route | ACP 双声道 | 已验证，Noctalia 无端口菜单 |
| Noctalia 和 Wiremix 直接选输出 | ACP + 双虚拟 Sink + Lua | **当前方案**，无需独立监听进程 |

### 低音扬声器的两种修复方式

早期用 `hda-verb` 把 0x1b 从输入切为输出，再解除左右声道静音。两条命令以及旧版禁止空闲挂起规则见[早期 HDA 记录](xingyao-audio-power.md)。禁止挂起能让播放设备保持打开，也可能增加功耗。重新上电后仍可能需要重写寄存器。

后来通过 hdajackretask 改变驱动初始化时看到的引脚定义，保留了 0x14 主扬声器和 0x21 耳机的原始设置。早期 0x90170121 试验中，用户确认低音、音量调节和听感静音正常，但系统静音时 Bass Speaker 硬件开关仍可显示开启。实际启动补丁为 0x90170151。当前手动切耳机时显式关闭两组扬声器开关。

### 自动切换为什么没有实现

预期流程是 0x21 检测插头 → ALSA 更新 Headphone Jack → UCM 报告耳机可用 → WirePlumber 选择输出。原机 Windows 可自动切换。Linux 下尝试拔出、插入、再拔出，七个支持检测的引脚和 GPIO 读数均为零，ALSA 的 Headphone Jack 始终为 off。内核跟踪捕获了手工标记，未捕获 HDA 插拔事件。Windows 热重启和 `trigger_sense=yes` 均未解决。具体的驱动或固件原因尚未确定。

若将来更换内核，先核对卡号，再分别在插入和拔出时比较：

```sh
amixer -c Generic_1 cget "iface=CARD,name=Headphone Jack"
sudo hda-verb /dev/snd/hwC1D0 0x21 GET_PIN_SENSE 0
```

若信号开始稳定变化，再评估恢复原厂 UCM 和自动选路。仅调高耳机优先级无法产生插拔信号。

### HiFi、Both 和 Everything

原厂 UCM 中 Speaker 与 Headphones 各自组成一个 HiFi profile，均包含 Mic1 和 Mic2。原机 Mic1 对应 AMD 数字麦克风，Mic2 对应 Realtek 输入。耳机曾被标为 unavailable，强制选择后即使硬件开关已开启，默认播放仍报 `No such entity`。

当时在用户目录建立指向系统 UCM 的链接树，用 WirePlumber 用户服务的 `ALSA_CONFIG_UCM2` 指向它。定制文件 `HDA/HiFi-analog.conf` 有两项改动：

1. 从 Headphones 的 Value 中移除 `JackControl "${var:hpjack}"`，允许手动选择耳机。用户确认可以出声。
2. 新增 `SectionDevice."Both"`，使用同一个立体声 PCM 和 Master。启用时打开 Speaker、Bass Speaker、Headphone，退出时关闭。两个 DAC 都从 channel 0 开始取数。两侧播放相同内容，使用耳机时仍会外放。

Everything 是 PipeWire 的虚拟输出。重建时使用 `libpipewire-module-combine-stream` 匹配三个 HiFi sink 中当前存在的一个。测试确认静音流可以经过它到达 Speaker 或 Headphones。它和 Both 的功能不同。后来移除了 Everything、UCM 链接树和 systemd 环境变量覆盖。当前原始 PCM 方案也不再提供原来的 Mic1/Mic2 两个入口。

另一项候选是 Pro Audio。原机枚举出一个播放和一个录音端点。没有验证用它实现独立分流，实际分流采用了下方两条路径。

### 四声道分流的两个版本

原机 ALSA 播放 PCM 报告通道数范围 [2, 4]，实测支持双声道与四声道。WirePlumber 的 `audio.channels` 在硬件支持范围内请求通道数。四声道模式的关键设置如下：

```ini
audio.channels = 4
audio.position = [ FL FR RL RR ]
session.suspend-timeout-seconds = 0
```

| 版本 | 物理输出 | 保持设备打开的方式 | 结果 |
|---|---|---|---|
| UCM Both + 四声道覆盖 | HiFi__Both__sink | 临时规则、常驻静音流 | 用户确认两个输出可用，音量需要调整 |
| 原始 PCM 四声道 | playback.0.0 | 固定规则、启动时短静音流 | 验证过通道映射，实际使用中遇到服务退出、默认输出变成 HDMI 和耳机模式漏音 |

两个版本都通过 `SET_CONNECT_SEL` 将 0x1b 选到输入索引 0，0x21 选到索引 1。两个 DAC 读取同一 stream 的 channel 0 和 2。下面的映射只适用于本机已核实的引脚连接。

| 两个 pw-loopback 创建的虚拟输出 | PCM 声道 | DAC | 引脚 |
|---|---|---|---|
| xingyao.Speakers | FL / FR | 0x02 | 0x14、0x1b |
| xingyao.Headphones | RL / RR | 0x03 | 0x21 |

后期调用链为 `xingyao-split.service → audio-split → 按需 pkexec split-pins split → 两个 pw-loopback`。为降低漏音风险，脚本用 pw-metadata 监听默认输出，仅当默认设备为 Speakers 时才解除两组扬声器静音。这也限制了耳机设为默认时的独立外放。原机曾出现切换后仍外放的情况，未能复现当时应用的连接，具体原因未确认。

虚拟输出、物理 PCM 软件音量和 ALSA Master 会共同影响响度。曾因多级衰减而声音过小，调高硬件增益后又过响。排查时应分层检查。曾见 pactl 显示后声道为零而 PipeWire 原生四路增益一致，可用 `pw-cli enum-params <节点ID> Props` 与 `pw-link -l` 交叉核对。

最终需求是手动二选一，双声道下两个 DAC 都能收到相同的立体声信号，因此切换三个硬件开关即可。旧分流脚本只在原机备份目录，当前安装不依赖它们。

### 双声道虚拟入口（已停用）

旧 xingyao-output.service 启动 audio-output --watch，两个 pw-loopback 共享 FL/FR，按默认设备用 amixer 切换硬件，不能独立播放。ACP 直接管理同一设备的两个端口，省去这些进程。原机迁移前的规则、脚本和服务备份在 `~/.local/state/xingyao-stereo.IsmE1p/`。
