# 集成说明：把 input_bringup_section.h 接进 h7_preinit_v89.c（生成 v90）

目标：在 **fb_screen_child（OOBE 渲染进程）启动之前**，从 sysfs 枚举 evdev 设备并 mknod 出
`/dev/input/eventN`，让 OOBE 的 `/dev/input/event*` 扫描能发现 `input_mt_wrapper` 触摸设备。
只需要 **1 个 include + 1 行调用**，不修改 OOBE 代码。

行号以 `work/boot-image/h7/h7_preinit_v89.c` 为准。

## 1. 放置头文件

```bash
cp work/input-bringup/patch/input_bringup_section.h work/boot-image/h7/
```

## 2. 加 include

在 v89 的 helper 定义之后（`mlog()` 定义结束、业务函数之前，约 **line 145–200** 区间，
与已有 `#include "ftrace_probe_section.h"`（如果 v89 已带 task-24 补丁）放一起）：

```c
/* task-26: recovery 触摸输入节点补齐（sysfs -> /dev/input/eventN） */
#include "input_bringup_section.h"
```

## 3. 加调用（唯一一行）

插入位置：v89 中 `/* DRM/framebuffer live-log child (skipped for a one-time VDI selftest run) */`
注释块 **之前**（约 **line 2128**；即 `if (!vdi_file_exists(VDI_DIR_A "/SELFTEST_ON"))`
和 `fb_screen_child()` 的 fork 之前），例如：

```c
    /* task-26: create /dev/input/event* from sysfs before OOBE starts */
    input_bringup_init();
    mlog("input bringup", 0);   /* 可选：在 preinit 日志里也留一行 */
```

这样 OOBE 启动时（fb_screen_child 里 splash 后进入 `fb_oobe_run`）就能在第一次
`oobe_input_open()` 扫描到设备；即使晚于 OOBE 启动，OOBE 也有 `oobe_input_rescan()`
每 5s 重扫（`touch_devs==0` 期间），仍会生效。

## 4. 预期产物

设备回 Android 后读取：

```powershell
$adb='D:\Program Files\platform-tools\adb.exe'; $s='DEVICE_SERIAL_REDACTED'
& $adb -s $s shell "su --no-pty -c 'cat /cache/h7-bringup/input-bringup-status.txt'"
& $adb -s $s shell "su --no-pty -c 'cat /cache/h7-bringup/preinit-status.txt | grep -i input'"
& $adb -s $s shell "su --no-pty -c 'dmesg | grep -a \"IB:\"'"    # 若你保留 kmsg 通道
```

期望 `input-bringup-status.txt` 类似：

```
start= 1
sys_input_dir= 1
event0 dev=13:64 name=qpnp_pon
event1 dev=13:65 name=gpio-keys
event2 dev=13:66 name=input_mt_wrapper
event3 dev=13:67 name=huawei,ts_pen
event_nodes= 4
```

其中关键行是 **`event2 dev=13:66 name=input_mt_wrapper`**（触摸）。
OOBE 侧预期日志从 `oobe start` 后面的数字可以看到 `oobe start = 2`（原先是 0）；屏幕左下角
触摸调试行出现 raw/mapped 坐标；点按可切换 4 页 OOBE。

## 5. 失败处理

| 现象 | 含义 | 处理 |
|---|---|---|
| `input-bringup-status.txt` 不存在 | 调用点没走到（include/调用位置在 cache 挂载之前或路径被跳过） | 确认调用位于 cache mount + `/mnt/cache/h7-bringup` 创建之后 |
| `sys_input_dir=0` | `/sys` 未挂载/不可读 | 在 v89 更早处显式 `mount("sysfs","/sys","sysfs",0,0)`；或把调用移到 `/usr/sys` 挂载之后（本目录代码会自动尝试 mount sysfs） |
| 只有 `event0/1`，没有 event2 | THP probe 未注册触摸设备（与 recovery kmsg 不符） | 抓取 recovery kmsg 的 `[I/THP]` 段确认 probe 是否完成；见实验计划 fallback（USB HID） |
| `event2` 存在但 OOBE 仍 `touch devs = 0` | OOBE 的 open/ioctl 探测不通过（例如 EVIOCGBIT 不含 ABS） | 用 `dmesg` 确认 input_mt_wrapper 能力；必要时用 `cat /sys/class/input/event2/device/capabilities/abs` 对照；OOBE 代码已检查 `EV_ABS` + ABS_MT 位 |
| `event2` 存在、OOBE 能开但触摸无反应 | THP 触摸 IC 未进入工作状态（recovery 模式、irq 被 disable） | 先试 USB HID 鼠标（见 TESTPLAN T2）；或检查 THP recovery 路径（`thp_setup_irq: disable irq` 之后是否有 enable） |

## 6. 不需要做的事（已排除）

- **不需要 insmod 触摸模块**：`/vendor/lib/modules` 里没有触摸 .ko（只有 gspca/lcd/llcc/mpq/msm11ad/rdbg/rmnet/wigig/wil6210），
  触摸驱动全部 `=y` 编进内核（`CONFIG_HUAWEI_THP=y` 等）。
- **不需要伪造 /dev/input 设备号**：sysfs `eventN/dev` 就是正确 major:minor（evdev major 13，minor=64+N）。
- **不需要改 OOBE 触摸解析**（除非走 USB 鼠标备选，见 `oobe-mouse-support.md`）。
