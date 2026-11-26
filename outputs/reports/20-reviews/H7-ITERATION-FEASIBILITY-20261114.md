> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# 迭代方法可行性研究报告（2026-11-14）

> 问题：能否避免"每次测试都要重启到 Android → 替换 recovery_ramdisk → 收集反馈"的昂贵循环？
> 结论：**可以，而且有两套可行路线**。首选"Android 侧 chroot 实验台"（无需重启、秒级迭代），
> 其次"recovery 批量 supervisor"（一次重启跑 N 个测试变体、不再逐次替换镜像）。

## 1. 现状：为什么现在的循环很贵

- 每轮流程：push 镜像 + dd recovery_ramdisk + `adb reboot recovery` + 测试窗口（deadman 30–150s）
  + 自动回 Android（~40–50s）+ restore 脚本 ⇒ **约 4–7 分钟/次**；
- 根本原因：**adb 只在 Android 可用**；自定义 recovery 环境里没有 adbd/gadget 控制通道
  （`run_recovery_test.ps1` 只能轮询 `sys.boot_completed=1` 判断回到 Android），
  所以每次反馈必须等设备自行重启回 Android 后从 /cache、/data 拉取。

## 2. 已实测的候选方案（含证据）

### 方案 A：Android 侧 chroot 实验台（无需重启，秒级迭代）— ✅ 已探针验证
在 Android 内以 root 建私有 mount namespace，把 donor 系统 EROFS 以 loop 只读挂载 + overlay，
建私有 binderfs 与 tmpfs /dev，chroot 后直接运行 H7 用户态服务；日志写 /data，adb 立刻可取。

已实测通过（本次探测，设备上直接执行，无刷机）：
1. Android root shell：uid=0、`cap_last_cap=38`、context `u:r:magisk:s0`；
2. 内核支持：erofs/overlay/f2fs/binder 均在 `/proc/filesystems`；`/dev/block/loop*` 与 `loop-control` 可用；
3. `losetup` donor `system.img`（4GB）→ `mount -t erofs -o ro` 成功（lower 目录内容正常）；
4. overlayfs 构建成功（lower=erofs, upper/work 在 /data）；
5. **私有 binderfs 实例挂载成功**（新 binder-control，节点 484,4..7），与 Android 系统 server 的 binder 互不影响；
6. tmpfs /dev + mknod 成功（null/zero/random/urandom/console/tty/ptmx/card0 等）；
7. `chroot` 进 H7 根后运行 `/system/bin/sh` 成功（H7SH-OK）；
8. **H7 `/system/bin/samgr` 在 chroot + 私有 binderfs 下持续运行**（6 秒内写出 ~18MB HiLog 错误日志，
   说明进程存活并反复尝试 hilog 连接；用跟踪 PID 正常终止，Android 自己的 samgr 未受影响）。

已验证的坑（必须规避）：
- **绝不能按名字杀进程**：probe3 用 `pkill -f '/system/bin/samgr'` 误杀了 **Android 自己的 samgr**
  → Android 立即重启（probe3 后设备离线，约 30s 恢复）。Android 本身也有 `/system/bin/samgr` 进程；
- **mount namespace 必须设私有传播**：`unshare -m` 后未 `mount --make-rprivate /` 时，
  实验台的挂载会泄漏到 Android 的 mount namespace（实测 `mount | grep h7-lab` 可见）；
  泄漏后再清理/解 loop 的过程中设备又重启了一次（原因未完全定位，判断与共享传播+残留 loop 挂载有关）；
- 实验台与 Android 共用内核/硬件：H7 服务若碰 DRM/GPU 会与 Android 显示栈冲突；
  HDF 内核驱动缺失问题在实验台同样存在（实验台只加速迭代，不改变硬阻塞）。

适用性：**适合 80% 的服务链/二进制/日志级调试**（samgr/HDF/render 行为、symlink 修复、
启动参数、日志采集），单次迭代秒级，adb 直接看日志。

### 方案 B：recovery 批量 supervisor（一次重启跑 N 个变体，不逐次换镜像）— ✅ 现行设施可直接支撑
- 我们的 preinit 已能挂载 donor/overlay、执行任意静态二进制/脚本、访问 /data（持久）。
- 做法：flash **一次** 通用 supervisor 镜像；supervisor 从 `/data/h7-iter/manifest.txt` 读取测试清单，
  依次执行 N 个 payload（每个有超时），日志写 `/data/h7-iter/out/<id>/`，全部跑完后回 Android；
  PC 端只用 adb：push 新 payload + manifest → 一次 reboot recovery → 跑 N 个 → 回 Android 后 pull 结果。
- 预期：每批 5–8 个测试只需一次 ~6–10 分钟窗口（含回 Android），均摊 ~1–2 分钟/测试；
  且 **不再需要每次构造/刷写 recovery_ramdisk 镜像**。
- 限制：仍是完整 recovery 环境（H7 init 作 PID1），适合硬件/完整启动/显示相关测试；批量期间无法交互式干预。

### 方案 C：recovery 内持久控制通道（彻底不重启）— ⚠️ 中等可行性，需原型
- 内核 config 实测支持：`CONFIG_USB_CONFIGFS=y`、`F_FS`、`NCM`、`F_MASS_STORAGE`、`F_HID` 等；
  **没有 RNDIS**（config 列表无 F_RNDIS）；有 CDC-NCM（网络 gadget）但 Windows 主机侧 NCM 驱动支持不确定；
- donor 有 **hdcd**（HarmonyOS Device Connector 3.2.0e，functionfs + `persist.hdc.mode.usb`，默认 disable）：
  理论上可在 recovery 里用 H7 param 服务开启 hdcd USB 模式，PC 用 OpenHarmony `hdc` 工具交互；
  但主机工具获取/驱动/认证未验证（本次未下载 hdc 工具，属未验证项）；
- 备选：自写 TCP/文件协议跑在 NCM 上（需 host 驱动）；或 F_FS 自定义协议（需自写 host 端）。
- 结论：值得后续做原型，但不作为第一步。

### 方案 D：USB mass-storage 文件交换（通用保底）
- 用 F_MASS_STORAGE 把 /data 上的镜像文件作为 U 盘暴露给 PC，设备/PC 轮流读写；
  USB 大容量存储驱动通用、无需主机特殊工具；但需要人工挂载/卸载的乒乓操作，非全自动。

## 3. 推荐路线（按投入产出）

1. **P1（首选，立即可做）Android chroot 实验台**：写一个静态 aarch64 "lab launcher"（我们已有大量
   freestanding 工具链/代码可复用），负责：私有 mount/pid namespace（`make-rprivate`）、loop+erofs+overlay、
   私有 binderfs、tmpfs /dev + mknod、bind /data（日志）/proc/sys（按需只读）、chroot、按 manifest 执行
   payload、硬超时、日志落 /data；PC 端用 adb push/pull + 一个 run-lab.ps1 脚本。
   预期：把常见迭代从 4–7 分钟降到 **10–30 秒**。
2. **P2（并行）recovery 批量 supervisor**：preinit 变体 + manifest/日志聚合 + 一次刷入多次测试；
   用于必须在完整 recovery 环境验证的项目（如 H7 init PID1、显示/硬件相关）。
3. **P3（可选）NCM/hdc 持久通道**：待 P1/P2 跑通后按需原型。

## 4. 风险与约束

- Android 稳定性：本轮探针期间出现 2 次 Android 重启（1 次已定位为误杀 Android samgr；1 次发生在
  泄漏 mount 清理过程中，未完全定位）。因此实验室必须：私有 namespace + 私有传播、禁止碰 Android 进程/
  挂载、每步硬超时、失败自动清理；并可接受"极端情况下 Android 会重启"（设备可自行恢复）。
- 遵守用户硬约束：实验台只对 donor 镜像做**只读 loop 挂载**、只写 /data 下的文件；
  不写 boot/ramdisk/dtbo/super/userdata 分区，不刷任何镜像。
- 实验台 ≠ recovery 环境：无法完全替代完整启动测试；HDF 内核缺失/GPU 缺失这两个硬阻塞依旧存在，
  实验台只解决"迭代速度"问题。
- SELinux/magisk 域：本轮实测 mount/mknod/chroot 均被允许；未观察到 avc 拒绝导致失败（hilog 报错来自 H7 自身缺 hilogd）。

## 5. 需要确认

是否批准按 P1 实施「Android chroot 实验台」原型（离线为主，0 次刷机，首次验证只需 adb 命令）？
若同意，我会先交付 lab launcher + run-lab 脚本 + 一份使用说明，并在现有设备上演示
"samgr → hdf/render 服务链加日志采集" 的秒级迭代，再决定是否继续做 P2。
