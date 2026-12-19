# 方案对照与试验记录

以下记录用于理解选型和排查旧配置。日常使用和安装见[当前配置](README.md)。历史方案的命令和配置不要叠加到当前配置中。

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

早期用 `hda-verb` 把 0x1b 从输入切为输出，再解除左右声道静音。两条命令以及旧版禁止空闲挂起规则见[早期 HDA 记录](#早期-hda-记录)。禁止挂起能让播放设备保持打开，也可能增加功耗。重新上电后仍可能需要重写寄存器。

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

旧 xingyao-output.service 启动 audio-output --watch，两个 pw-loopback 共享 FL/FR，按默认设备用 amixer 切换硬件，不能独立播放。ACP 直接管理同一设备的两个端口，省去这些进程。

## 早期 HDA 记录

**旧方案使用 `On`。** WirePlumber 直接使用 ALC256 的原始 HDA 播放与录音设备。外放修复分两层：WirePlumber 让播放节点在空闲时保持打开；HDA 命令把第二组扬声器接通。前者不会替代后者。

### 用户配置：WirePlumber 0.5

两份文件都放在 `~/.config/wireplumber/wireplumber.conf.d/`。不需要在 `/etc/wireplumber/` 放重复规则。PCI 地址 `c2_00.6` 属于原机；若新机地址不同，要同时替换两份配置中的匹配名称。

**`51-xingyao-audio.conf`：选择 Realtek HDA 通路。** 只对板载声卡关闭 ACP（声卡配置管理），不禁用 AMD 硬件驱动。默认输入走 Realtek 的 `Generic_1`。HiFi 下的 `Mic1` 是 AMD ACP-PDM，本机使用该录音通路时得到接近恒定负满幅的数据；HiFi 的 `Mic2` 才是 Realtek。录音增益与外放单独调整。

```ini
monitor.alsa.rules = [
  {
    matches = [ { device.name = "alsa_card.pci-0000_c2_00.6" } ]
    actions = { update-props = { api.alsa.use-acp = false } }
  }
]
```

**`60-xingyao-speaker-no-suspend.conf`：只禁止板载播放节点空闲挂起。** 不匹配录音、HDMI 或蓝牙节点。此规则针对原始 PCM 节点，改回 HiFi 后不会匹配 HiFi 的扬声器节点。

```ini
monitor.alsa.rules = [
  {
    matches = [ { node.name = "alsa_output.pci-0000_c2_00.6.playback.0.0" } ]
    actions = { update-props = { session.suspend-timeout-seconds = 0 } }
  }
]
```

应用两份规则只需 `systemctl --user restart wireplumber.service`，会短暂中断声音。**已验证：** 播放结束后节点保持 `IDLE`，ALC256 保持 `active`，PCM 不关闭。代价是板载声卡的空闲功耗可能增加。**尚未确认：** 启用第二组扬声器后，暂停再播放是否仍保持饱满。此规则不保证引脚状态跨整机睡眠或重启保留。若只想恢复空闲省电，可停用 `60-xingyao-speaker-no-suspend.conf` 并重启 WirePlumber，不必改动第一份规则。

### 外放：启用第二组扬声器

`0x14` 是主扬声器，不需要覆盖。第二组扬声器的 `0x1b` 固件默认值是 `0x411111f0`，上电后作为输入，输出放大器静音。**本机听感已确认：把 `0x1b` 设为输出并解除静音，音乐更饱满。** 当前安装改用启动补丁。

以下两条命令只适用于上述主板与子系统、`0x1b` 选中 DAC `0x02` 且 EAPD 已开启的拓扑。`hwC1D0` 是原机设备号，在新机上不要硬编码。Arch 软件包 `alsa-tools` 提供 `hda-verb`。拔掉耳机，保持较低播放音量：

```sh
sudo hda-verb /dev/snd/hwC1D0 0x1b SET_PIN_WIDGET_CONTROL 0x40
sudo hda-verb /dev/snd/hwC1D0 0x1b SET_AMP_GAIN_MUTE 0xb000
```

两个命令只改当前寄存器。恢复默认时，先对同一引脚执行 `SET_AMP_GAIN_MUTE 0xb080`，再执行 `SET_PIN_WIDGET_CONTROL 0x20`。没有安装开机或唤醒时重放命令的服务。此前的四声道 `copy` 是播放映射，不会把处于输入模式的引脚改成输出。

参考：[同机型引脚与 DAC 对照](https://www.cnblogs.com/gokoruri/p/23071181)、[Ubuntu 同机型实现](https://acgnworld.github.io/xingyao-p916f-linux-audio-fix/)。
