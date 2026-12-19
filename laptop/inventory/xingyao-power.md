# 星耀 14 · 性能模式与热键

适用硬件：P916F-STX，原机 BIOS 1.06，AMD Ryzen AI 9 H 365。

## 性能：区分固件切档、桌面提示和 Linux 电源策略

| 功能 | 本机方案 | 边界 |
|---|---|---|
| 切换硬件档位 | **`Fn+X`** 由嵌入式控制器（EC）处理，在均衡和性能两档间切换。`huawei_wmi` 提供模式事件：`0x0041` = Balanced，`0x0042` = Performance。 | 切档不依赖 OSD（屏幕通知）；没有弹窗不等于没有切档。 |
| niri 桌面提示 | 来源 `~/.local/src/Mechrevo-Xingyao-14-Performance-Mode-OSD/`。`scripts/mechrevo-hotkey-monitor.sh` 对应 `~/.local/bin/mechrevo-hotkey-monitor.sh`；`systemd/mechrevo-hotkey-osd.service` 对应同名用户单元。依赖 `libnotify`、桌面通知服务和用户读取内核事件日志的权限。 | 脚本识别两个事件码后调用 `notify-send`；它不设置 CPU 功耗，也不调用 `powerprofilesctl`。 |
| Linux 电源策略 | `power-profiles-daemon` 使用 `amd_pstate` 和 `amd-pmf` 的 `platform_profile`。Linux 提供 `power-saver`、`balanced`、`performance` 三档；原机选择 `power-saver`，平台对应 `low-power`。 | 这三档不是 `Fn+X` 的两档。当前 OSD 脚本不做联动，不要用桌面策略名推断 EC 档位。 |

`~/.local/src/mechrevo-xingyao14-linux-tweaks/` 是**可选参考**：`tools/mechrevo-ctl/` 支持经 WMI 设置性能模式，其 OSD 联动面向 KDE；`tools/mr-power/` 用 RyzenAdj 调整处理器功耗上限。上游验证环境为 BIOS `1.15`、CachyOS、KDE；本机为 BIOS `1.06`、Arch、niri。复现本机的两档切换和提示不需要这些工具，也不需要直接写 EC 或功耗上限。
