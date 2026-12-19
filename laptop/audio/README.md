# 星耀 14 · ACP 双声道手动切换

[历次方案对照和故障排查](history.md)

## 日常使用

在 Noctalia 的 Output 中选 **Headphones** 或 **Speakers**。Wiremix 用 `wiremix -v output`，按 j/k 选中设备，按 **d** 设为默认。虚拟设备显示 No route selected 属正常现象，实际端口由底层 ACP 管理。插拔仍需手动选择。两路共享一个物理输出，切换是全局的，先暂停私密内容再切换。

- [WirePlumber 声卡规则](51-xingyao.conf)启用 ACP、关闭 UCM。[Xingyao Stereo](acp/profile-sets/xingyao.conf) 保留双声道 PCM 和 Realtek 麦克风。
- [PipeWire 双声道回环](60-xingyao-sinks.conf)把两个虚拟 Sink 的 FL/FR 接到底层同一对声道。无需独立 pw-loopback 进程。
- [WirePlumber 组件](60-xingyao-switch.conf)将底层节点标为 Audio/Sink/Internal，并加载 [Lua 规则](xingyao-switch.lua)。默认 Sink 变化或声卡恢复时按名称匹配 ACP Route，选择其他设备时不修改板载路由。

| 默认 Sink | ACP 端口 | 主扬声器、低音 | 3.5 mm 耳机 |
|---|---|---|---|
| xingyao.speakers | [xingyao-speakers](acp/paths/xingyao-speakers.conf) | 开 | 关 |
| xingyao.headphones | [xingyao-headphones](acp/paths/xingyao-headphones.conf) | 关 | 开 |

本机实测 Wiremix 的 d 键、静音流、硬件开关及音频服务重启。Noctalia 界面与实际听感待验。两条硬件路由音量均设为 50%，虚拟耳机 60%、扬声器 30%，两级音量叠加。初次迁移时保留了耳机静音，Wiremix 按 m 解除。若虚拟设备已解除静音仍无声，用 `wpctl status -n` 查看物理 analog-stereo 节点的音量和静音状态。先调低音量再试听。

## 同型号新机复现（Arch Linux）

将本目录放在 `~/dotfiles/laptop/audio`，保留目录结构。下列步骤根据原机配置整理，尚未在另一台机器上验证。日常切换无需 polkit。下方列出音频依赖和硬件检查工具。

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
cd ~/dotfiles/laptop/audio/hda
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
cd ~/dotfiles/laptop/audio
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
