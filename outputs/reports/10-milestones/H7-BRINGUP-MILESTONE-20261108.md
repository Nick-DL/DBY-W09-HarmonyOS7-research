> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 移植里程碑报告（2026-11-08 00:00，北京时间）

本文记录接手后第一轮实机推进的**已完成、已实测**成果。所有刷写只发生在 `recovery_ramdisk` 分区，正常启动链（boot/ramdisk/dtbo/super/userdata）从未改动，每轮结束均已核对基线哈希。

## 1. 一句话结论

**HarmonyOS 7 供体的首阶段与二阶段 init 已经在 DBY-W09（骁龙 865，原厂 4.19.157 recovery 内核）上真实运行**：
init_early 成功挂载全部 5 个供体 EROFS 分区并 `switch_root` 到 H7 system，随后 exec
`/bin/init --second-stage`；二阶段 init 启动后因缺少内核接口（首要怀疑 `OpenHarmony param 驱动
/dev/__parameters__`，DBY 4.0 源码确证无此驱动）而快速重启/被看门狗复位。距离“点亮屏幕/进桌面”还需：
自定义内核（param 驱动 + legacy binder + 其他接口）、vendor 侧显示兼容层、data/metadata 独立镜像。

## 2. 已打通的零风险测试通道（本项目的核心资产）

| 项目 | 结论 | 证据 |
|---|---|---|
| 正常启动 initrd 来源 | `ramdisk` 分区（2 MiB，ANDROID! v0，gz 载荷 1,322,962 B） | 实时 DT `/chosen` 的 `linux,initrd-start/end` = 0xf0000000/0xf0142fd2 恰好等于 gz 长度；`boot.img` 内嵌 519,986 B ramdisk 不参与正常启动 |
| recovery 启动 initrd 来源 | `recovery_ramdisk` 分区（36 MiB，v0，gz 29,099,169 B） | 替换后能执行我们的 PID1；stock recovery 菜单实测可进 |
| 进入 recovery 的方式 | `adb reboot recovery`（BCB 写 boot-recovery），**不要用长按音量上（那是 eRecovery）** | 本机 stock recovery 实测进入；`ro.boot.bootreason=recovery` |
| 失败自动回退 | 我们的 initrd 第一件事清 BCB（misc 前 1 KiB），并启动 150 s deadman 子进程强制重启回 Android | 多轮实测：正常 43~71 s 自动回到 Android |
| 回滚 | Android 内 root `dd` 写回 `/data/h7-bringup/rollback/recovery_ramdisk-stock.img` | 已多次执行并核对 `b6fa0371…` 与基线一致 |
| 最坏情况 | 长按电源 10~15 s 强制关机→重开机（正常系统）；fastboot 通道已实测（`unlocked: yes`，可 `fastboot flash recovery_ramdisk`） | Step A/B 实测 |

关键脚本与镜像：
- `work/boot-image/build_h7_c5.sh` + `work/boot-image/h7/h7_preinit_v3.c`（最新 initrd 构建）
- `work/flash-session/run_recovery_test.ps1`（通用刷写+启动+自动收尾脚本）
- `outputs/candidate-h7-c5/recovery_ramdisk-h7-c5.img`（sha256 `eee62b45…ee96`）
- 本地/设备侧回滚镜像、基线 manifest：`outputs/baseline-20261107/`

## 3. 逐轮实测时间线

| 轮次 | 观察到的现象 | 结论/修正 |
|---|---|---|
| R1(v1) | 无限重启（3 s/轮）：mount /data 返回 -EPERM，shim 重启但未清 BCB | 必须第一件事清 BCB；mount 不带 flags 可成功（v3 diag 证实） |
| R1v2 | 清 BCB 生效，43 s 自动回 Android；mount 仍 -EPERM | 定位到带 MS_NOATIME/flags 的 mount 失败；改为 plain mount |
| R1v3(diag) | 全链路打通：PID1 运行、mount /data /cache、loop0 附加、EROFS 挂载、读供体 system、写日志、自动重启 | 通道成立；donor 文件因从 /data/local/tmp `mv` 继承 fscrypt 策略导致 open 返回 -ENOKEY |
| C2(v1 initrd) | init_early 被 exec 并运行约 20 s，无输出后重启 | 需要更好的日志/看门狗；donor2 改为 `cp` 去策略 |
| C3 | 挂在“从 sysfs 读 misc 设备号并 mknod”步骤（日志停在此处），设备卡死需人工强制重启 | 移除该步骤；加入早期 deadman；清理 fd |
| C4 | init_early 成功 switch_root 到 /usr；logger 之后看不到 /proc（需保留 procfd） | loop 1~4 附加失败：本内核 loop 次设备号是稀疏的（loop1=7:8） |
| **C5** | **5 个 loop 全部附加成功、5 个分区全部挂载、init_early switch_root 成功、exec 二阶段 init 成功**；二阶段 init 约 0.1 s 后写 bbox 重启原因并重启/被看门狗复位；PID1 快照显示 `init` 处于 D 状态 | 下一阶段 = 自定义内核补 param 驱动等 + vendor fstab 覆盖 + data/metadata |

## 4. 实测得到的 H7 行为细节（一手）

C5 的 kmsg 捕获中 init_early 自己的日志（`[1:init_early.orig][pid=1][BEGET]…`）显示：
1. `/usr`、`/vendor`、`/chip_prod`、`/sys_prod`、`/cust` 全部按我们写的 `/system/etc/fstab.required`
   （loop0…loop4、erofs、无 hvb）挂载成功，`/dev/loop0` 识别为 erofs；
2. `switch_root to /usr finish`；
3. `start init second stage` → `[1:init]` 二阶段进程出现，cmdline 为
   `/bin/init --second-stage 21324406`；
4. 二阶段随后写 bbox `sreason_str` 并复位（或 PID1 进入 D 状态后被硬件看门狗复位）。
5. 二阶段 init 字符串确证需要 `/dev/__parameters__/`、`/dev/binder`、`/dev/access_token_id`、
   `/dev/bbox`、`/dev/dma_heap`、`/dev/block/by-name/<part>`、`/vendor/etc/fstab.<hw>`；
   存在多条 `[startup_failed] … system reboot!` 致命路径。
6. DBY 4.0 源码核对：**无** param 驱动、**无** dma_heap、**有** `fs/hmfs`、有 accesstokenid/blackbox/dsm；
   已由 kernel-patcher 移植 sender-info/codesign/DRM master/msm_gem/dsmm，且新内核 `BINDERFS=n`
   （提供 legacy `/dev/binder`）。

## 5. 下一阶段（按优先级）

1. **自定义内核**（kernel-patcher task-4/7）：移植 OpenHarmony param 驱动 `/dev/__parameters__`；
   评估启用 HMFS；给 dma-heap 方案；产出新 Image.gz。
2. **组装 K1 候选**：`recovery.img` = stock recovery 载入方式 + 新 Image.gz + 原 DT block（脚本
   `work/boot-image/build_kernel_bootimg.py` 已就绪），initrd 继续用 C6；先验证自定义内核能启动，
   再验证二阶段 init 是否越过 param/fatal 点。
3. **C6 initrd**：vendor 侧覆盖 `fstab.KirinT93B`（bind-mount/tmpfs 覆盖，无需重打包 EROFS）；
   创建 `/dev/bbox`、`/dev/dma_heap`（若内核有）、data/metadata 独立镜像（f2fs/ext4）；
   PID1 快照 + kmsg 全量落盘（已具备）。
4. **显示**：H7 需要重写为 DRM/msm + KGSL 的 composer，参考 SM-G986N 的 composer C bridge；
   触摸走标准 evdev 可复用。
5. 之后才是 data 初始化、SELinux、HUKS/TEE、桌面应用链。

## 6. 风险与边界

- 所有结论来自 recovery 模式的自定义 initrd；**正常启动链仍是原厂 4.3**，未做任何启动候选。
- 二阶段 init 的致命原因尚未 100% 证实（param 驱动是强嫌疑，auditor task-6 正在补证据）；
  在拿到证据前不宣称“只差 param 驱动”。
- 每轮测试可能让设备卡死，需要长按电源强制重启；测试期间应保持人在场。
- 设备分区未改：仅 recovery_ramdisk 曾被替换，现已恢复 stock（sha `b6fa0371…`），
  boot/ramdisk/dtbo 与基线一致。
