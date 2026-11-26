# I1 验证计划（v90 + input_bringup_section.h）

前提：Lead 生成 v90（在 v89 上按 `patch/INTEGRATION-v89.md` 加 include + 1 行调用），
用现有 `work/harness-v2/tools/build_probe_image.sh --tag dsXX --base v90 ...` 构建，
只刷 recovery_ramdisk（boot/ramdisk/dtbo 不动，回滚同既有流程）。预计消耗 **1 次**测试。

## T1（首选）：mknod 触摸节点后 OOBE 可交互

### 步骤
1. `cp work/input-bringup/patch/input_bringup_section.h work/boot-image/h7/`
2. v90 中：`#include "input_bringup_section.h"`（helper 之后）；
   在 `/* DRM/framebuffer live-log child */` 注释块之前（约 v89 line 2128）加入：
   ```c
   input_bringup_init();
   mlog("input bringup", 0);
   ```
3. 构建、刷 recovery_ramdisk、重启进 recovery（与 ds95/ds96 相同流程）。
4. OOBE 出现后**用手指点按/滑动**（尤其第一页"继续/开始"按钮），观察是否切页。
5. 设备回 Android 后采集：
   ```powershell
   $adb='D:\Program Files\platform-tools\adb.exe'; $s='DEVICE_SERIAL_REDACTED'
   $dst='D:\MatePad11\HarmonyOS7-DBY-W09\work\input-bringup\collected\dsXX'
   New-Item -ItemType Directory -Force -Path $dst | Out-Null
   foreach($f in 'input-bringup-status.txt','preinit-status.txt','h7-ds.log',
                 'h7-kmsg-ds.txt','ftrace-last.txt','ftrace-probe-status.txt'){
     & $adb -s $s pull "/cache/h7-bringup/$f" "$dst\$f" 2>$null
   }
   ```

### 判定
| 证据 | 含义 | 结论 |
|---|---|---|
| `input-bringup-status.txt` 含 `event2 dev=13:66 name=input_mt_wrapper` 与 `event3 ... huawei,ts_pen`，`event_nodes>=2` | 节点创建成功，触摸设备在 recovery 可用 | 看 OOBE 是否可交互 |
| OOBE 日志 `oobe start = 2`（原 0）且屏幕左下出现坐标调试行 | OOBE 已接管触摸 | **成功**；继续测点按切页/语言选择 |
| OOBE `oobe start = 2` 但触摸无反应 | 设备节点在、但 THP 未产生事件（recovery 下 IC/irq 状态） | 转 T2（USB HID），并保留 kmsg 的 THP 段分析 |
| `oobe start` 仍 0 且 status 里 event2 不存在 | sysfs 里没有 event2（与 ds95 kmsg 不符，可能调用时机/路径问题） | 检查 status 的 `sys_input_dir`、`event*` 行；必要时把调用提前到 `/usr` 挂载前（sysfs 已在 /sys） |
| status 文件不存在 | 调用点未走到（被 include/编译宏跳过） | 检查 v90 include 位置与调用是否在 cache mount 之后 |

### T1 预期产物（一次测试即可拿到）
1. recovery 环境触摸 evdev 设备清单 + 节点创建结果（`input-bringup-status.txt`）；
2. OOBE 是否从自动演示切换为真实触摸（`oobe start = N` + 屏幕坐标行 + 实际切页）；
3. 若失败，`h7-kmsg-ds.txt` 的 THP 段（`thp_setup_irq: disable irq` 之后是否 enable、IC 是否上电）
   用于决定 T2 或更深修复。

## T2（备选，仅在 T1 失败时）：OTG USB 鼠标

1. 插 USB-A/Type-C OTG 鼠标（最好带 USB hub 也可接键盘）；
2. 跑同一 v90（T1 的 mknod 代码会把鼠标 evdev 节点也建出来，无需改代码即可在 status 看到
   `name=USB Optical Mouse` 一类条目）；
3. 若 recovery kmsg 没有 `usb 1-1: new ... device`/`hid-generic`/event 节点：说明 OTG host 模式未生效，
   需先解决 USB 角色切换（DBY 的 TYPEC_TCPM/UCSI 未编译，角色由 PMIC/charger extcon 控制；
   该路径在 recovery 未验证，风险中）；
4. 若节点出现，按 `patch/oobe-mouse-support.md` 给 OOBE 加 EV_REL/EV_KEY 鼠标解析（约 60–100 行），
   再测点击切页。

## 预算与回滚

- T1 一次即可判定"节点缺失"假设；T2 视情况 0–1 次。
- 每次只写 recovery_ramdisk；结束按既有流程恢复原厂 recovery_ramdisk 并核对基线哈希。
- 本改动只新增 preinit 代码与状态文件，不修改内核/驱动/分区表。
