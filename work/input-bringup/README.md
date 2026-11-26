# I1：recovery 环境触摸/USB 输入可用性调查（task-26）

作者：kernel-patcher。日期：2026-11-09。**只读分析 + 离线产出；未写设备分区、未重启设备。**
分析时设备未连接 ADB（`adb devices` 为空），因此 "Android 侧 /vendor/lib/modules 实时清单" 用
**工作区已有的 baseline vendor-modules 备份**核对；设备在线时可用文末只读命令复核。

## 0. 一句话结论

**触摸驱动是内核内建的、recovery 启动时已经 probe 成功并注册了 evdev 设备（input2=input_mt_wrapper，
input3=huawei,ts_pen）；OOBE 失败的唯一原因是 initramfs 里没有 ueventd/DEVTMPFS 自动建节点，
`/dev/input/event*` 不存在。**
→ 修复 = preinit 从 `/sys/class/input/eventN/dev` 枚举并 **mknod `/dev/input/eventN`**（1 个 include + 1 行调用），
**不需要 insmod 任何模块**。见 `patch/input_bringup_section.h` 与 `patch/INTEGRATION-v89.md`。

## 1. 证据链（全部离线可取，见 `evidence/`）

### 1.1 触摸驱动是 =y，不是模块

- 运行内核 config（`outputs/baseline-20261107/kernel.config`）：
  `CONFIG_INPUT_TOUCHSCREEN=y`、`CONFIG_INPUT_EVDEV=y`、`CONFIG_HUAWEI_TOUCH_SCREEN=y`、
  `CONFIG_HUAWEI_HOST_TS_KIT=y`、`CONFIG_HUAWEI_THP=y`、
  `CONFIG_HUAWEI_THP_QCOM=y`、`CONFIG_HUAWEI_THP_NOVATECH=y`、`CONFIG_HUAWEI_THP_GOODIX=y`、
  `CONFIG_HUAWEI_THP_ILITEK=y`（HIMAX/SYNAPTICS/FOCALTECH 等 THP 适配 =n）。
- `/vendor/lib/modules` 备份（baseline 已抓，manifest 有 sha256）**只有**：
  `gspca_main.ko lcd.ko llcc_perfmon.ko mpq-adapter.ko mpq-dmx-hw-plugin.ko msm_11ad_proxy.ko rdbg.ko
   rmnet_perf.ko rmnet_shs.ko wigig_sensing.ko wil6210.ko` + `modules.{load,dep,softdep,alias}`。
  **没有任何 himax/novatek/goodix/focaltech/synaptics/touch .ko**；`modules.load` 里也没有触摸模块。
  → 触摸不可能是"recovery 没 insmod"导致的。
- 内核 kallsyms 佐证 THP/触摸框架都在运行内核里：`thp_probe`/`thp_register_dev`/`thp_init_sysfs`/
  `touch_screen`/`input_register_device`/`evdev_*`/`synaptics_rmi4_*`/`goodix_*`/`ts_pen_*`。
- （参考）`lcd.ko` vermagic = `4.19.157-perf+ SMP preempt mod_unload modversions aarch64`，
  与内核匹配；但它是显示模块备份，与触摸无关。

### 1.2 recovery 启动时 THP 确实注册了触摸输入设备

从既有 recovery 运行日志 `outputs/flash-readiness/ds95-logs/kmsg.txt`（与 ds87/ds88/ds96、
b0-m3 完全一致）中可直接看到：

```
input: qpnp_pon as /devices/.../input0
input: gpio-keys as /devices/.../input1
[I/THP] thp_probe: in
[I/THP] thp_probe: lcdkit not init, need wait       (765ms)
[I/THP] thp_probe: in                                (892ms, kworker retry)
[I/THP] thp_parse_feature_config:support_vendor_ic_type 5
[I/THP] thp_probe:out                               (892ms: probe 完成)
[I/THP] thp_register_dev: called                    (990ms)
[I/THP] touch_driver_init: called                   (990ms)
[I/THP] get_boot_into_recovery_flag_qcom recovery_mode = 1
[I/THP] thp_get_finger_resolution_magnification:recovery_flag = 1, ret = 1
input: input_mt_wrapper as /devices/virtual/input/input2   (1022ms)
input: huawei,ts_pen as /devices/virtual/input/input3      (1022ms)
[I/THP] thp_setup_irq: disable irq                  (1023ms, probe 阶段)
[I/THP] touch_driver_module_init: called            (1023ms)
[I/THP] thp_check_register_status:goodix not config in dts
[E/THP] touch_driver_module_init: register fail
[I/THP] touch_driver_module_init: called
[E/THP] thp_check_register_status: thp have registerd
```

要点：
- 触摸设备 **input2/input3 在 preinit 启动前（~1.02s）就注册好了**（preinit 的 mount cache 在 ~1.13s）；
- THP 明显感知并适配 recovery（`recovery_mode=1`、`recovery_flag=1`、`ic power off, not send cmd to fw`）；
- `goodix not config in dts` 说明 DBY 实际不是 goodix IC；`support_vendor_ic_type 5` 是 THP 选择的
  vendor IC 类型，对应配置里 `HUAWEI_THP_{NOVATECH,GOODIX,ILITEK}` 之一（具体哪一个由 DTS 决定，
  不影响本修复：input_mt_wrapper 虚拟输入设备已在，事件由 IC 驱动喂给它）。
- Android 侧 `hardware.txt` 也证实同样的设备：`input2: input_mt_wrapper`（handlers `event2`，EV=b 含 KEY/ABS）、
  `input3: huawei,ts_pen`（handlers `event3`）。
  → 所以 **sysfs 里 `/sys/class/input/event2`、`event3` 在 recovery 也存在**，只是 `/dev` 下没有节点。

### 1.3 根因：initramfs 没有 ueventd/DEVTMPFS

- 内核 `# CONFIG_DEVTMPFS is not set`：内核不会自动建 `/dev` 节点；
- recovery initramfs 里 preinit 只 mknod 了自己需要的一小批节点（dri/kmsg/binder/ion/…），**没有 /dev/input**；
- OOBE 的 `oobe_probe_event()` 只扫 `/dev/input/event0..`；文件不存在 → `touch_devs=0` → 进入自动演示。
  OOBE 代码本身有 5s 重扫逻辑（`oobe_input_rescan`，仅当 `touch_devs==0`），所以**只要节点在 OOBE 运行期间出现，
  就能自动接管**——这为"在 fb 子进程启动前 mknod"给出了安全余量。

## 2. 最小验证方案（1 次实机，改动极小）

**新文件**：`patch/input_bringup_section.h`（freestanding，raw syscalls，`ib_` 前缀）。
它做：

1. 确保 `/sys` 可读（必要时 `mount("sysfs","/sys","sysfs")`），并 mkdir `/dev/input`；
2. for idx 0..31：读 `/sys/class/input/event{idx}/dev`（内容形如 `13:66`），
   `mknod /dev/input/event{idx}`（字符设备，major/minor 来自 sysfs，0666）；
3. 读 `/sys/class/input/event{idx}/device/name`，把 `eventN dev=M:m name=...` 写入
   **`/mnt/cache/h7-bringup/input-bringup-status.txt`** 并 fsync；同时打 `/dev/kmsg` 的 `IB:` 行；
4. 若 sysfs 一个都没读到，退回硬编码 evdev 规则 `13:64..13:69`（evdev minor = 64+input minor）；
5. 返回创建的节点数。

**集成**（`patch/INTEGRATION-v89.md`）：v89 加 `#include "input_bringup_section.h"` + 在
`fb_screen_child` fork 前（约 line 2128）调用 `input_bringup_init();`。**不需要 insmod、不需要改 OOBE**。

**预期（一次测试即可判定）**：
- `input-bringup-status.txt` 出现 `event2 dev=13:66 name=input_mt_wrapper`、`event3 ... huawei,ts_pen`，
  `event_nodes=4`（或 ≥2）；
- OOBE 的 `mlog("oobe start", ui.touch_devs)` 从 `0` 变成 `2`；屏幕左下触摸调试行出现坐标；点按切换 4 页 OOBE。

## 3. 为什么不是 insmod（回答任务问题 1）

| 问题 | 结论 |
|---|---|
| /vendor/lib/modules 有触摸 .ko 吗？ | **没有**（只列 11 个 wifi/wigig/rmnet/lcd/perf 模块，`modules.load` 也没有触摸） |
| vermagic | 现有模块都是 `4.19.157-perf+ SMP preempt mod_unload modversions aarch64`（lcd.ko 实测）；但触摸无模块可 load |
| insmod 依赖 | 不适用；触摸驱动 `=y` 编译进内核（`CONFIG_HUAWEI_THP=y` 等） |
| recovery 为什么没 /dev/input | 内核已 probe/注册 evdev（input2/3），但 initramfs 无 ueventd、DEVTMPFS=n → 无 `/dev/input/*` 节点 |
| mknod 现有设备节点可行吗 | **可行且正是本方案**：从 `/sys/class/input/eventN/dev` 取 major:minor（evdev major 13，minor 64+N） |

## 4. 备选：USB HID 鼠标/键盘（任务问题 4）

内核配置（`kernel.config`）：
- `CONFIG_HID=y`、`CONFIG_HID_GENERIC=y`、`CONFIG_HID_MULTITOUCH=y`、`CONFIG_USB_HID=y`、
  `CONFIG_USB_HIDDEV=y`、`CONFIG_INPUT_EVDEV=y` → usbhid 会创建 evdev `eventN`，与触摸一样是 `/dev/input` 节点。
- `# CONFIG_INPUT_MOUSEDEV is not set` → **没有 `/dev/input/mice`**，必须走 evdev。
- `CONFIG_USB_DWC3=y` + `CONFIG_USB_DWC3_DUAL_ROLE=y`、`CONFIG_TYPEC=y`（但 `TYPEC_TCPM`/`TYPEC_UCSI` =n）、
  `CONFIG_EXTCON=y`/`EXTCON_USB_GPIO=y`：OTG host 模式要靠 DBY 的 PMIC/charger extcon 角色切换，
  recovery 环境是否自动进入 host 未验证 → 作为 **T2 备选**，先插 OTG 鼠标看 recovery kmsg 是否出现
  `usb 1-1: new ... device` / `hid-generic`；若没有 host 模式，需先切 data role（该机型 recovery 下未验证，风险中）。
- OOBE 若要支持鼠标需改输入解析（当前只认 EV_ABS/ABS_MT）：
  `patch/oobe-mouse-support.md` 给出最小改动（EV_REL 累计光标 + EV_KEY/BTN_LEFT 点击 + EV_SYN 成帧 + 光标绘制）。

## 5. 风险与待确认

1. **触摸 IC 在 recovery 是否真的出事件**：kmsg 显示 THP 注册了 input 设备并 `thp_setup_irq: disable irq`；
   OOBE 交互测试将直接给出答案（设备节点 + 事件是否可读）。若节点在但无事件，说明 recovery 下 THP/IC
   未进入上报状态（例如 irq 未重新 enable/IC 未上电），此时转 USB HID 备选（T2）。
2. **本分析时设备不在线**：未能实时核对 `/sys/class/input` 与 `/vendor/lib/modules`；但 recovery kmsg
   （同一内核、同一恢复启动）已经证明 input2/3 注册；文末给出设备在线时的只读核对命令。
3. OOBE 的坐标映射：`input_mt_wrapper` 的 ABS 范围来自 THP（`EVIOCGABS`）；OOBE 已用 ioctl 获取 min/max，
   预期无需硬编码；若出现镜像/偏移，用 OOBE 左下角的 raw/mapped 调试行校准。
4. 该修复不碰 kernel/boot 分区、不需要 insmod；只改 recovery_ramdisk 测试镜像，回滚方式与既有轮次一致。

## 6. 设备在线时的只读核对命令（不会写设备）

```powershell
$adb='D:\Program Files\platform-tools\adb.exe'; $s='DEVICE_SERIAL_REDACTED'
& $adb -s $s shell "su --no-pty -c 'uname -a'"
& $adb -s $s shell "su --no-pty -c 'ls -l /vendor/lib/modules'"
& $adb -s $s shell "su --no-pty -c 'cat /proc/modules'"
& $adb -s $s shell "su --no-pty -c 'ls -l /sys/class/input'"
& $adb -s $s shell "su --no-pty -c 'for f in /sys/class/input/event*/dev; do echo \$f \$(cat \$f); done'"
& $adb -s $s shell "su --no-pty -c 'for f in /sys/class/input/event*/device/name; do echo \$f \$(cat \$f); done'"
& $adb -s $s shell "su --no-pty -c 'dmesg | grep -aiE \"thp|input_mt_wrapper|ts_pen|touch\" | tail -40'"
```
（这些只读；若设备未 root 可去掉 `su --no-pty -c`，普通 shell 大多也能读 sysfs 与 /proc/modules。）

## 7. 交付文件

| 文件 | 内容 |
|---|---|
| `patch/input_bringup_section.h` | **可直接 include 的 C 段**（sysfs 枚举 + mknod + 状态文件/kmsg 日志 + 硬编码兜底） |
| `patch/INTEGRATION-v89.md` | v89 精确插入位置（1 include + 1 行调用）与预期日志/失败处理 |
| `patch/oobe-mouse-support.md` | USB HID 鼠标的 OOBE 解析改动建议（EV_REL/EV_KEY/BTN_LEFT + 光标 + 点击映射） |
| `experiments/TESTPLAN.md` | 1–2 次实机验证步骤、判定树、采集命令 |
| `scripts/00_offline_recon.sh` / `01_thp_oobe_recon.sh` / `02_compile_smoke.sh` | 可复跑取证/编译校验 |
| `evidence/00-offline-recon.txt` / `01-thp-oobe-recon.txt` / `02-compile-smoke.txt` | 证据原文（含 THP recovery kmsg 全文摘录） |
