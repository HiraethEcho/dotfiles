# 星耀 14：板载音频与性能模式

适用硬件：`P916F-STX`，原机 BIOS `1.06`，AMD Ryzen AI 9 H 365。下面的声卡修正只针对 **Realtek ALC256（`0x10ec0256`），子系统 `0x1d05e004`**。同名笔记本不一定使用相同的主板或声卡接线。

当前音频方案见[扬声器和有线耳机手动切换](xingyao-audio.md)。下方音频章节保留旧配置和排查记录。当前 51-xingyao.conf 允许空闲挂起。

## 旧版音频：原始 HDA 输出、第二组扬声器与手动耳机切换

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

`0x14` 是主扬声器，不需要覆盖。第二组扬声器的 `0x1b` 固件默认值是 `0x411111f0`，上电后作为输入，输出放大器静音。**本机听感已确认：把 `0x1b` 设为输出并解除静音，音乐更饱满。** 不需要旧的 `hda-jack-retask.fw`、启动用 modprobe 覆盖、旧的增益恢复服务或 Wine。

以下两条命令只适用于上述主板与子系统、`0x1b` 选中 DAC `0x02` 且 EAPD 已开启的拓扑。`hwC1D0` 是原机设备号，在新机上不要硬编码。Arch 软件包 `alsa-tools` 提供 `hda-verb`。拔掉耳机，保持较低播放音量：

```sh
sudo hda-verb /dev/snd/hwC1D0 0x1b SET_PIN_WIDGET_CONTROL 0x40
sudo hda-verb /dev/snd/hwC1D0 0x1b SET_AMP_GAIN_MUTE 0xb000
```

两个命令只改当前寄存器。恢复默认时，先对同一引脚执行 `SET_AMP_GAIN_MUTE 0xb080`，再执行 `SET_PIN_WIDGET_CONTROL 0x20`。没有安装开机或唤醒时重放命令的服务。此前的四声道 `copy` 是播放映射，不会把处于输入模式的引脚改成输出。

### 有线耳机：手动选路

3.5 mm 插头插入和拔出时，ALSA `Headphone Jack` 均为 `off`，`0x21 GET_PIN_SENSE` 均为 `0x0`。这两个信号不能触发自动切换。耳机通路本身可用：在 `0x1b` 处于输入模式时，静音 `Speaker`、打开 `Headphone`，只有耳机出声。

早期试验用过 `tools/speaker-route.py`，当前仓库未收录该脚本。下表保留当时的命令含义。

| 命令 | 作用 |
|---|---|
| `python tools/speaker-route.py check` | 只读核对硬件与引脚状态，不需提权。外放目标是 `0x40: OUT`、输出放大器 `[0x00 0x00]`。 |
| `python tools/speaker-route.py speakers` | 关闭耳机输出，启用两组内置扬声器。 |
| `python tools/speaker-route.py headphones` | 先静音两组扬声器，再启用耳机；不改主音量或录音增益。 |

切换模式时在独立 Herdr pane 中运行，由 `sudo` 授权 HDA 写入。不要配置定时器无条件解除扬声器静音。**从双扬声器模式切到耳机后的防漏音效果，仍需用非私密音频验收。**

参考：[同机型引脚与 DAC 对照](https://www.cnblogs.com/gokoruri/p/23071181)、[Ubuntu 同机型实现](https://acgnworld.github.io/xingyao-p916f-linux-audio-fix/)。

## 性能：区分固件切档、桌面提示和 Linux 电源策略

| 功能 | 本机方案 | 边界 |
|---|---|---|
| 切换硬件档位 | **`Fn+X`** 由嵌入式控制器（EC）处理，在均衡和性能两档间切换。`huawei_wmi` 提供模式事件：`0x0041` = Balanced，`0x0042` = Performance。 | 切档不依赖 OSD（屏幕通知）；没有弹窗不等于没有切档。 |
| niri 桌面提示 | 来源 `~/.local/src/Mechrevo-Xingyao-14-Performance-Mode-OSD/`。`scripts/mechrevo-hotkey-monitor.sh` 对应 `~/.local/bin/mechrevo-hotkey-monitor.sh`；`systemd/mechrevo-hotkey-osd.service` 对应同名用户单元。依赖 `libnotify`、桌面通知服务和用户读取内核事件日志的权限。 | 脚本识别两个事件码后调用 `notify-send`；它不设置 CPU 功耗，也不调用 `powerprofilesctl`。 |
| Linux 电源策略 | `power-profiles-daemon` 使用 `amd_pstate` 和 `amd-pmf` 的 `platform_profile`。Linux 提供 `power-saver`、`balanced`、`performance` 三档；原机选择 `power-saver`，平台对应 `low-power`。 | 这三档不是 `Fn+X` 的两档。当前 OSD 脚本不做联动，不要用桌面策略名推断 EC 档位。 |

`~/.local/src/mechrevo-xingyao14-linux-tweaks/` 是**可选参考**：`tools/mechrevo-ctl/` 支持经 WMI 设置性能模式，其 OSD 联动面向 KDE；`tools/mr-power/` 用 RyzenAdj 调整处理器功耗上限。上游验证环境为 BIOS `1.15`、CachyOS、KDE；本机为 BIOS `1.06`、Arch、niri。复现本机的两档切换和提示不需要这些工具，也不需要直接写 EC 或功耗上限。
