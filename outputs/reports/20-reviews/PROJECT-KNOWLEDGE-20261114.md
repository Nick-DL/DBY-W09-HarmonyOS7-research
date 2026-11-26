> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# DBY-W09 × HarmonyOS 7 移植项目全景知识报告（2026-11-14 22:35）

> 目的：把本项目从「接手上一个 agent 的报告」以来的研究进展、工具用法、关键发现、踩坑、
> 后续方案与猜测完整沉淀下来，供下一个接手者（人或 AI）零上下文接手。
> 阅读顺序建议：第 1-3 节了解全局 → 第 6-8 节是当前最活跃的实验室/H7 init 战场 → 第 9-11 节是下一步。

---

## 1. 环境与硬约束（必须遵守）

- 设备：华为 MatePad 11 **DBY-W09**，骁龙 865（kona），底层 HarmonyOS 4.3，内核 `4.19.157-perf+`；adb serial `DEVICE_SERIAL_REDACTED`。
- 工具：Windows 主机；adb/fastboot 在 `D:\Program Files\platform-tools\`；WSL2 Ubuntu（root）；项目目录 `D:\MatePad11\HarmonyOS7-DBY-W09`（WSL 内 `/mnt/d/MatePad11/HarmonyOS7-DBY-W09`）。
- **用户硬约束**：只允许写 `recovery` / `recovery_ramdisk` 分区；**绝不**写 boot/ramdisk/dtbo/super/userdata；每轮实机测试后必须 `restore_recovery.ps1` 并核对全部基线哈希；进入 recovery 只能用 `adb reboot recovery`（不允许 fastboot boot）。
- 基线哈希（2026-11-07 采集，每次恢复后核对）：
  - recovery: `956417584d2deb409761316f262732859e356a15cb5fe85436df3d5f141c5548`
  - recovery_ramdisk: `b6fa03712bc979964f6f1a703a841a201e6116edfe80e994b280ab7b62ab2295`
  - boot: `678e06c999c95590cd1aaca4ff0760e75a08d671b40afe9dce23e482ad9e6163`
  - ramdisk: `5c20e4781f701e075ab30d3f8389172435e5591579bb5971f1b29331862fddc0`
  - dtbo: `51a5d7b81bc149765c1b4038e9aba5917392cd7370e029ea9f1b2933a8970c0c`
- 当前状态（2026-11-14 22:35）：Android 正常运行（uptime 900s+，无 panic），h7lab 已 down；未做任何分区写入。

---

## 2. 目标（用户明确）

在 DBY-W09 上**看到真正的 HarmonyOS 7 界面**（OOBE/桌面）；显驱/适配可以不完善，能渲染出可交互界面即可。
双线历史：
1. 自绘/混合 OOBE 线：**已交付**（自绘 4 页 OOBE + 触摸，见第 4 节），作为保底成果；
2. 真实 H7 渲染线：当前主攻方向（render/composer/foundation/appspawn 链 → 真实 OOBE）。

---

## 3. 迭代方法演进（为什么现在用 Android 侧实验室）

历史上每轮测试流程：改 preinit 源码 → 构建 recovery_ramdisk 镜像 → 写 recovery_ramdisk → `adb reboot recovery` → deadman 自动回 Android → 拉 /cache、/data 日志 → 恢复原厂。**4–7 分钟/次**，根本原因是自定义 recovery 内没有 adbd/控制通道。

方法可行性研究（`outputs/reports/H7-ITERATION-FEASIBILITY-20261114.md`）结论：
- **A. Android 侧 chroot 实验室（已实现，主力）**：Android root 下用私有 mount namespace + 私有 binderfs + tmpfs /dev + loop 挂载 donor 镜像 + chroot 运行 H7 用户态。**无需重启、adb 直接交互，秒级迭代**。
- **B. recovery 批量 supervisor（未实现）**：一次刷入，按 manifest 跑 N 个用例再回 Android；适合必须在完整 recovery 环境（H7 init PID1 等）验证的场景；预计 1–2 分钟/用例。
- **C. recovery 持久 USB 控制通道（未实现）**：内核支持 configfs/F_FS/NCM（**没有 RNDIS**）；donor 有 `hdcd`（HarmonyOS Device Connector 3.2.0e，默认 disable），但主机 hdc 工具/驱动未验证。可作为后续 P3。
- D. USB mass-storage 乒乓交换（保底，需人工挂载/卸载）。

---

## 4. 自绘 OOBE 交付物（已完成，保底）

`outputs/candidate-final/`：
- `recovery_ramdisk-h7-oobe-touch.img` sha256 `9bcdc65c8db6c7adcd6e081a0e2e2c198db24b02e4718e09507c76df55bfb8ac`（推荐：4 页 OOBE + 触摸就绪）
- `recovery_ramdisk-h7-oobe.img` sha256 `dddbb59e86d58d73f49690eb9eccf0ed16af5f66f1d081e38dbf0be5f2ea7e6b`
- `recovery_ramdisk-h7-firstui.img` sha256 `67b3f4beeae6473c1fe22e310af4870e4dbce873aacb36fcd37d31a1d22f6d19`
- 截图：`oobe-welcome/language/network/done.png`、`oobe-contact-sheet.png`、`oobe-touch-welcome.png`
- 文档：`MANIFEST.md`、`FLASH-AND-ROLLBACK.md`、`FINAL-STATUS-20261109.md`

实测：写 recovery_ramdisk 后启动即见 OOBE；主色 #0A59F7、H7 球体背景、中文点阵；触摸设备已就绪（`touch devs=1`）。**不影响真实 H7 渲染线**，可随时刷入演示。

---

## 5. 真实 H7 渲染线：recovery 阶段的关键结论（务必记住）

### 5.1 "render_service 启动即 AP_S_PANIC" 的根因（已解决一半）
- **erofs symlink 读取 = 内核复位**：ds124 单变量实验：直接读 `/system/lib64/platformsdk/libhdi.z.so`（symlink → `../chipset-sdk-sp/libhdi.z.so`）→ 设备 ~7s 复位；读真实路径 `chipset-sdk-sp/libhdi.z.so` → 不复位（ds123）。
- **规避方案**：overlay upper 里为 `platformsdk` 下 **46 个 symlink**（共 86 个，其中 46 个指向 chipset-sdk-sp 真实文件）预置真实文件副本（PC 侧生成 tar，不经过设备的 erofs symlink 读取）。ds127 实测：**render_service 稳定运行 150s+ 不再复位**。
- **render_service 可以初始化成功**（ds128）：hilog/kmsg 出现 `RS` 初始化、`PARAM SystemSetParameter name bootevent.renderservice.ready`、`main, load_policy`... 说明用户态渲染服务本身能起来。
- **后续阻塞 = HDF 内核驱动缺失**：ds131 用 ptrace 追踪 `hdf_devmgr`：`open("/dev/dev_mgr")` 失败 → 读 `/chip_prod/etc/hdfconfig/hdf_default.hcb`、`/system/etc/hdfconfig/hdf_pnp.cfg` → **exit code 1**。DBY 4.19 内核没有华为 HDF `dev_mgr` 驱动节点 → display composer HDI 服务起不来 → render 请求 `display_composer_proxy Get` 失败后退出。
- **GPU 缺失**：H7 原生 GPU 是 Maleoon（`libmaleoon_v300.so`，SONAME `libhvgr.so`，需要 `/dev/hvgr0`）；DBY 无此节点。H7 的 Mesa 是 zink→Vulkan，镜像内没有 llvmpipe/swrast/lavapipe/SwiftShader。EGL 加载链：`libEGL.so::LoadVendorDriver` → `/vendor/lib64/chipsetsdk/libEGL_impl.so` → `libmaleoon_v300.so`。

### 5.2 测试结果签名（历史恢复）
- `run_recovery_test.ps1` 输出 `RESULT=android after Ns`；N≈71–95s ⇒ 早期复位；N≈194s ⇒ 完整跑完 deadman 无复位。
- 图形线实机预算：ds87–ds129 共约 44 次（已用）；此后全部改为 adb-only 实验室，不再消耗刷机预算。

### 5.3 其他历史结论（简要）
- 无法刷入自编译 boot/recovery：ABL 签名/AVB 校验限制（kernel patch 通道不可用）。
- H7 init 在 recovery 作 PID1 时能启动，但当时的 ServiceStart 无效（task-8 结论，未细究）；recovery 线后期用"root 模式手工起服务"绕开。
- B0 伴跑 runner、DBY composer/buffer VDI 原型、H7 init cfg 改造等历史工作在 `work/` 下（见第 12 节路径清单）。

---

## 6. h7lab：Android 侧 H7 实时调试实验室（当前主力工具）

### 6.1 位置与组成
`work/h7lab/`：
- `h7lab.c`：freestanding 静态 aarch64 启动器（~63KB 二进制），负责 namespace/mount/binderfs/进程管理/trace/init；
- `build.sh`：`clang -target aarch64-linux-gnu -nostdlib -static -O2 -fno-stack-protector -fno-builtin -Wno-everything -fuse-ld=lld -Wl,-e,_start -o h7lab h7lab.c`（依赖 WSL 内 clang/lld）；
- `run-lab.ps1`：PC 侧封装（push/up/down/status/ps/exec/spawn/stop/tail/svc/killall/devmode/shadow/mounts/clean/runscript）；
- `lab-upper.tar`：PC 侧预生成的 overlay-upper 种子（约 10.8MB）；
- `build_upper4.sh`（最新）：生成种子 tar + `MANIFEST`（52 个文件）；
- `patch*.sh`：历史补丁脚本（6–21），记录演进；
- `README.md`：使用说明（含 ROUND39 更新）。

### 6.2 工作原理（`h7lab up` 时）
在 Android root（magisk 域）中：
1. `unshare(CLONE_NEWNS)` 并 `mount --make-rprivate /`（**必须**，否则挂载泄漏到 Android）；
2. loop 挂载 `/data/h7-port-test-store/` 下的 donor 镜像：`system.img`、`donor2/vendor.img`、`chip_prod.img`、`sys_prod.img`、`cust.img`、`data.img`(f2fs)、`metadata.img`(ext4)；
3. `system.img` erofs 只读挂到 `/data/h7-lab/sysro`，**tmpfs** 挂 `/data/h7-lab/ovl` 后做 overlay 根 `/data/h7-lab/usr`（lower=sysro，upper/work 在 tmpfs；**绝不能用 /data/f2fs 当 upper**，会触发 Huawei `ovl_copyattr` WARNING 甚至重启）；
4. 在 `/usr` 里挂 vendor/chip_prod/sys_prod/cust（erofs 只读）、proc、sysfs（尝试 ro）、tmpfs dev/tmp/cache/log、H7 data(f2fs)/metadata(ext4)、`/data/h7-lab/logs` bind 到 `/usr/log/lab`；
5. `/usr/dev` 建 tmpfs + 设备节点（urandom/random/null/zero/full/tty/ptmx/console；`kmsg`→null；`dri/card0` 默认 **safe stub=(1,3)**，`h7lab devmode real` 才用真实 226,0）+ Kirin 假设备节点（oeminfo/nvme/hicrypto/... 指向 null）+ **私有 binderfs**（挂 `/dev/binderfs` 后 symlink binder/hwbinder/vndbinder，绝不碰 Android 的 /dev/binder）；
6. `/dev/__parameters__/{label}/param_*`：**稀疏 3MiB 文件**（ftruncate 系统调用号 **46**），目录包含 `u:object_r:default_param:s0` 等（samgr mmap 这些文件，空/短文件会 SIGBUS）；
7. fake selinuxfs：`/sys/fs/selinux` 挂 tmpfs 并提供 enforce=0 等（注意：libselinux 用 statfs 识别 selinuxfs，假 tmpfs 会被判"未挂载"，所以对 init 的 load_policy 无效——真正解决靠第 7.2 的 lib 补丁）；
8. **seed 复制**：读 `/data/h7-lab/upper-seed/MANIFEST`（每行一个相对路径），逐文件 copy 到 `/data/h7-lab/ovl/upper/...`，日志 "seeded files (manifest)=N"；
9. 写 `/data/h7-lab/status=ready`，supervisor 进程（PID 记录在 `/data/h7-lab/run/supervisor.pid`）常驻，每 1s `wait4(-1,WNOHANG)` 收尸。

### 6.3 命令速查
| 命令 | 作用 |
|---|---|
| `h7lab up` / `down` / `status` | 建/拆/查实验室（超级用户） |
| `h7lab ps` | 列出 lab 进程（扫描 `/proc/<pid>/root == /data/h7-lab/usr`） |
| `h7lab exec <cmd...>` | 进入 lab 命名空间执行命令（chroot 后），stdout/stderr 实时回 adb |
| `h7lab spawn <name> <cmd...>` | 后台执行，日志到 `/data/h7-lab/logs/<name>.log`，pid 到 `run/<name>.pid` |
| `h7lab stop <name>` / `killall` | 停止 |
| `h7lab tail <name> [lines]` / `log` | 看日志（建议 grep -v HiLogBase） |
| `h7lab svc <samgr|hdf|composer|allocator|render|all>` | 内置服务启动模板 |
| `h7lab trace <cmd>` | ptrace 逐 syscall（输出量大；支持 SIGBUS/SIGSEGV 时打印 si_addr + /proc/pid/maps 行） |
| `h7lab init` | 在 lab 内新建 pid namespace，PID1 启动 H7 `/bin/init --second-stage 20000000`；fake cmdline、kmsg FIFO、fake sysrq |
| `h7lab size <path>` | （初次实现有缺陷：未 chroot，直接 stat Android 路径，慎用） |
| `h7lab devmode safe|real` | 控制 `/dev/dri/card0` 是 null 还是真实 226,0（改完要 down/up） |

PC 侧（run-lab.ps1，`-Action` 参数）：push/up/down/status/ps/exec/spawn/stop/tail/svc/killall/devmode/shadow/mounts/clean/runscript。

### 6.4 部署/使用流程（每次设备重启后）
```powershell
$adb="D:\Program Files\platform-tools\adb.exe"
& $adb -s DEVICE_SERIAL_REDACTED push D:\...\work\h7lab\h7lab /data/local/tmp/h7lab
& $adb -s DEVICE_SERIAL_REDACTED push D:\...\work\h7lab\lab-upper.tar /data/local/tmp/lab-upper.tar
# 首次或种子更新时（否则可跳过）：
& $adb shell "su --no-pty -c 'rm -rf /data/h7-lab; mkdir -p /data/h7-lab/upper-seed; tar xf /data/local/tmp/lab-upper.tar -C /data/h7-lab/upper-seed'"
& $adb shell "su --no-pty -c 'chmod 755 /data/local/tmp/h7lab; /data/local/tmp/h7lab up'"
# 之后：exec/spawn/tail/init ...
& $adb shell "su --no-pty -c '/data/local/tmp/h7lab down'"
```
**注意**：adb push 每次都会把文件权限重置为 0644，执行前必须 `chmod 755`（否则 "can't execute: Permission denied"）。

### 6.5 踩坑大全（信息差重点）
1. **绝不按名字杀进程**：Android 系统自身有 `/system/bin/samgr`（system uid 进程 957）；早期实验 `pkill -f /system/bin/samgr` 误杀 Android samgr → Android 立即重启。
2. **私有 binderfs 必不可少**：若把 Android `/dev`（含真 binder）bind 进 chroot，H7 samgr 会尝试对 Android binder 设置 context manager → 破坏 system_server → Android 重启。必须挂新的 binderfs 实例。
3. **mount namespace 传播必须 private**：只 `unshare -m` 不改传播，挂载会泄漏回 Android（实测 `mount | grep h7-lab` 可见），后续清理/loop detach 时可能把 Android 搞崩。
4. **overlay upper 用 tmpfs**：放 /data(f2fs) 上会让 H7 进程写 overlay 时触发 `ovl_copyattr+0x78/0xe0` WARNING（Huawei 内核插件），曾导致 Android 重启。
5. **platformsdk 的 symlink 目标绝不能读 erofs**：触发 Huawei erofs_4_14 插件 `erofs_iget` kernel BUG（bbox 已实锤，见第 7 节）。必须在 PC 侧把真实文件放进 seed。
6. **ftruncate 系统调用号 = 46**（不是 77）；空文件 mmap 会 SIGBUS（param_selinux 81920 bytes、param_sec_dac 2MiB 都会被 mmap）。
7. **FIFO reader / 后台子进程必须重定向 stdio**，否则继承 adb shell 的管道导致命令永久挂起（现象：adb 命令卡死、设备仍正常）。
8. **`h7lab init` 的 pid 文件 bug**：当前 `run/init.pid` 记录的是中间父进程，真正 PID1 是它的子进程（差 1）；下轮修。
9. `/proc/cmdline` 的 fake bind 必须在 **mount 新 proc 之后**（G 里 mount proc 会覆盖掉之前的 fake）；当前版本先 bind fake cmdline 再被覆盖 = fake cmdline 实际无效（但不影响 lib 补丁路线）。
10. **traced init（ptrace + pid ns）会让 H7 init 的 musl loader 找不到库**（`h7lib-init.out` 出现一堆 "Error loading shared library ..."）；原因是 tracer 在 pid ns 外的 ptrace 交互，具体未根治 → 目前 `init` 用 untraced 版本。
11. seed 递归复制不稳定（d_type/嵌套目录），已改 MANIFEST 清单；`build_upper4.sh` 每次都要重新生成 tar 并重新解包。
12. Android toybox 没有 `strings`/`od` 等完整工具；H7 toybox 有时因 lib 依赖失败；日志过滤用 `grep -v HiLogBase`。
13. WSL 里执行命令避免内联引号地狱：一律写 `.sh`/`.ps1` 文件再调用（本项目多次被 PowerShell/WSL 引号坑）。
14. HilogBase 噪声：H7 程序连不上 hilogd 会向 stderr 刷 "HiLogBase: Can't connect to server. Errno: 2"，会淹没真正输出；`tail` 时过滤。
15. `h7lab ps` 通过 `/proc/<pid>/root` 判断 lab 进程；被 chroot 的 H7 进程 root 指向 `/data/h7-lab/usr` ✓。

---

## 7. bbox 取证：AP_S_PANIC 的真相（本轮最大突破之一）

### 7.1 方法（信息差）
Huawei 设备有 blackbox：**每次 panic 前的完整内核 kmsg 保存在 `/data/log/bbox/<时间戳>-<id>/last_kmsg`**（约 1MB，root 可读）。
获取：
```bash
adb shell "su --no-pty -c 'ls -lt /data/log/bbox | head'"
adb shell "su --no-pty -c 'cp /data/log/bbox/<ts>/last_kmsg /data/local/tmp/b.txt; chmod 644 /data/local/tmp/b.txt'"
adb pull /data/local/tmp/b.txt
# 分析：grep -aE 'Kernel panic|Unable to handle|BUG:|Call trace|pc :|ovl_copyattr' b.txt
```
脚本：`work/h7lab/bbox_list.sh`、`bbox_panic.sh`、`find_bbox.sh`；已拉取的分析件在 `outputs/lab-p1/bbox/bbox-{2212,2200,2130}.txt`。

### 7.2 三次 dump 的结论
- **21:30**（h7lab 早期 shadow 拷贝实验）：
  `kernel BUG at vendor/huawei/chipset_common/plugins/kernel/erofs_4_14/inode.c:160`，`pc: erofs_iget+0x598/0x5a0` → **Huawei erofs 插件读 symlink 目标时的内核 BUG**（与 ds124 用户态复位实验完全对应）。
- **22:00 / 22:12**（H7 init 启动到 load_policy 成功之后）：
  `Unable to handle kernel NULL pointer dereference`，`pc: sysrq_handle_crash+0x20/0x30`，调用栈 `__handle_sysrq ← write_sysrq_trigger ← proc_reg_write ← vfs_write` → **H7 init 的 bootfail 处理器主动写 `/proc/sysrq-trigger`（内容 'c'）触发内核 crash**，内核日志里还有 `bootfail: func: process_panic_event ... dump stack trace for panic`。
- 三次都先出现 `WARNING: ... ovl_copyattr+0x78/0xe0`（overlayfs 插件）作为前兆。
→ **AP_S_PANIC 实际有两类**：(a) bootfail 主动 sysrq crash（可用户态规避）；(b) erofs 插件 BUG（已用 upper-seed 规避）。**不是 render_service 自身业务崩溃**。

### 7.3 规避实现
- `h7lab init` 在 lab 内把 `/proc/sysrq-trigger` **bind 到普通文件** `/data/h7-lab/logs/null`；H7 init 写 'c' 时只落进文件（实测 `od -c` 可见 `c`），**Android 不再 panic**。
- 但 bootfail 仍判定失败（init 写 sysrq 后挂起，见第 8 节）。

---

## 8. H7 init 在实验室里的当前状态（最前沿）

### 8.1 已达成
- H7 `/bin/init --second-stage 20000000` 在 lab 内作为 **PID1** 成功运行，kmsg 实拍到完整启动日志：
  `init finish` → `LoadSelinuxPolicy` → **`main, load_policy success.`**
- **SELinux policy 卡点的绕过方法（关键）**：
  - 现象：init 的 `selinux_adp` 插件调用 H7 libselinux 的 `getenforce` 系列失败（Android 已加载自己的 policy，lab 里 fake selinuxfs 又被 statfs 判非 selinuxfs）→ `main, load_policy failed.` → init 退出。
  - 解决：**二进制 patch H7 `libselinux.z.so`**（放在 overlay upper 的 `system/lib64/platformsdk/` 和 `chipset-sdk-sp/`），把两个导出函数入口改成 `mov w0,#0; ret`：
    - `security_getenforce`：vaddr `0x1541c` → **文件偏移 0x1441c**（`.text vaddr 0xea4c / file 0xda4c`，即 file_off = vaddr-0x1000）
    - `is_selinux_enabled`：vaddr `0x14bc4` → 文件偏移 `0x13bc4`
    - 补丁字节：`00 00 80 52 C0 03 5F D6`
  - 同时 seed 里放入 recovery 线用过的 5 个 stub：`libinit_bootDetector.z.so`、`libload_policy.z.so`、`reboot_trap.so`、`kick_pid1.so`、`trace_lite.so`（来自 `work/harness-v2/build/ds100/initramfs/`）。
- 另有：param workspace 目录/文件、fake cmdline（selinux=permissive）、fake selinuxfs、fake `/proc/sysrq-trigger`。

### 8.2 最新实测（2026-11-14 22:2x）
- `h7lab init` 后：PID1 init 持续存活（nanosleep 等待），fork 出 2 个子进程但都成 zombie（未回收）；
- fake sysrq 文件内容 = `c`（bootfail 确实尝试触发 panic），**Android 未重启**（uptime 900s+）；
- **重大进展**：init 的 param service 起来后，手工 `h7lab spawn samgr /system/bin/samgr` → **samgr 稳定存活 7s+**（此前在 lab 里总是退出）；随后 `h7lab spawn hdf /system/bin/hdf_devmgr` → **hdf_devmgr 也存活**。
  → 说明之前 samgr 退出是缺 init 的 param service，而不是服务本身问题；**service 链可以在 lab 里搭起来**。

### 8.3 卡点分析
- init 走到 `boot stage: init finish` 后，bootfail 判定失败（写 sysrq 'c'），init 挂起（不再启动 cfg 里的服务、不回收子进程）。
- 需要知道 bootfail 的判定条件（读 misc/partition？bootevent 超时？`bootfailno`/`boot_detector_enable` cmdline？）。当前 fake cmdline 把 `boot_detector_enable=1` 改成 0 **似乎未生效**（可能被 mount proc 覆盖，见 6.5 第 9 条）。

---

## 9. 下一步方案（按优先级，含推测/未验证项）

### 9.1 让 H7 init 继续（P2.0，最高优先）
1. **修 fake cmdline 时序**：在 mount 新 proc 之后、exec init 之前 bind fake cmdline（并确认 `boot_detector_enable=0`、`selinux=permissive` 真的被 init 读到——可通过 init 日志或 /proc/self/cmdline 验证）。
2. **让 bootfail 判成功**：
   - 通过 H7 param 服务写 `bootevent.*`（init 的 param service socket 在 `/dev/unix/socket/paramservice`；用 `/system/bin/param set/get` 测试，需先过滤 HiLogBase 噪声确认连通性；需要知道 bootfail 等待的 bootevent 名单——从 donor `/system/etc/init/*.cfg` 的 `"bootevents"` 字段收集）；
   - 或 patch overlay 里的 bootfail 相关 lib/init 逻辑（未定位到独立 lib；`boot_detector_init.c` 编译在 init 内部，可能要 patch `/bin/init` 二进制）。
3. 修 `h7lab` 的 init.pid（用 pipe 把 PID1 的 pid 传回 client）。
4. 让 init 正常拉起服务后：用 `h7lab ps`/`tail` 观察 samgr/hilogd/hdf 等是否被启动。

### 9.2 不依赖 init 的手工服务链（并行推进）
已验证：`samgr`、`hdf_devmgr` 在 lab 中存活。下一步：
- `composer_host` = `/vendor/bin/hdf_devhost -i 12 -n composer_host -p -8 -s 2`；`allocator_host` = `-i 11 -n allocator_host`；
- 这两个需要 **HDF dev_mgr 内核驱动**（DBY 内核缺失 `/dev/dev_mgr`）→ 大概率起不来。可选：
  - a) 做 **fake `/dev/dev_mgr`**（字符设备 ioctl 模拟）——高风险高成本；
  - b) 绕过 HDF：让 render 使用我们自己的 **DBY composer/buffer VDI**（历史 work 里有 DBY VDI 原型，`work/graphics-line/vendor-transplant/`）；
  - c) 自写最小 display composer 服务（走 binder/SA），需要逆向 H7 display HDI 接口（成本高）。
- render_service 在没有 composer 时会重复请求 `display_composer_proxy` 并退出（recovery 线已验证）；需要先有 composer。
- GPU：即使 render 起来，EGL 依赖 Maleoon（`/dev/hvgr0`、`libmaleoon_v300.so`）→ 需要软件 GL/Vulkan（自建 SwiftShader/lavapipe，1–7 天）或自写 EGL/GLES shim（工作量更大）。**这是真实 H7 UI 的最终硬门槛之一**。

### 9.3 实验室其他可能
- **`h7lab trace`** 修好 init pid ns 下的使用（目前 traced init 有 loader 问题，可改为只 trace smgr/render 等普通服务，已可用）。
- **假 hilogd/hilog**：按 `hilogd.cfg` 的 socket 名（hilogInput=DGRAM、hilogOutput/Control=SEQPACKET，路径在 `/dev/unix/socket/`）实现，可吸收 H7 日志并去掉 HiLogBase 噪声，甚至把 H7 日志落盘。
- **批量/持久通道**：B（recovery 批量 supervisor）和 C（USB NCM/hdc）仍未做。

### 9.4 回灌 recovery 候选镜像
lab 中验证过的文件/配置可直接搬到 recovery_ramdisk 候选：
- overlay upper 里的 patched `libselinux.z.so`、5 个 stub、46 个 platformsdk 真实 .so；
- fake `/proc/sysrq-trigger`（在 preinit 里 mknod/bind 到普通文件）可**防止 recovery 线 H7 init 触发 AP_S_PANIC**；
- fake cmdline 注入 selinux=permissive；
- 已实现的 symlink 影子化逻辑（preinit v113–v117 代码）。

---

## 10. 关键文件/路径速查

### 项目内
- `work/h7lab/`：实验室（见第 6 节）
- `work/boot-image/h7/`：recovery preinit 各版本（v75–v119，v113+ 含 symlink 影子化；`fb_screen.h`/`oobe_ui.h`/`splash_section.h` 是自绘 OOBE）
- `work/harness-v2/`：probe 镜像构建与多探针（`tools/build_probe_image.sh`、`build/ds*/initramfs/*` 含 5 个 stub 的初版）
- `work/flash-session/`：`run_recovery_test.ps1`、`restore_recovery.ps1`
- `work/graphics-line/`：ftrace-probe、syscall-probe、static-re、render-probe2、vendor-transplant、software-fallback 等历史分析
- `work/b0-runner/`、`work/input-bringup/`、`work/oobe-ui/`、`work/donor-libs/` 等
- `outputs/candidate-final/`：OOBE 候选镜像与文档（见第 4 节）
- `outputs/reports/`：全部轮次报告（`H7-ROUND*.md`，最新 ROUND39）；重要专题：
  - `H7-ITERATION-FEASIBILITY-20261114.md`（三条迭代路线）
  - `H7-LAB-P1-20261114.md`、`H7-LAB-P1.1-20261114.md`（实验室交付）
  - `H7-ROUND37/38/39-*.md`（H7 init、bbox、fake sysrq）
- `outputs/lab-p1/bbox/`：bbox last_kmsg 分析件
- `outputs/flash-readiness/`、`outputs/baseline-20261107/`（含 stock 镜像与 kernel config）

### 设备上
- `/data/h7-port-test-store/`：`system.img`(4GB)、`donor2/{vendor,chip_prod,sys_prod}.img`、`cust.img`、`data.img`(8GB f2fs)、`metadata.img`(64MB ext4)、`dby-vdi/`、`dby-vdi-backup/`
- `/data/h7-lab/`：实验室状态（usr 根 overlay、upper-seed、logs、run、status、loops、devmode）
- `/data/local/tmp/h7lab`、`lab-upper.tar`
- `/data/log/bbox/`：每次 panic 的 last_kmsg（取证关键）
- `/cache/h7-bringup/`：recovery 线历史日志（h7-kmsg-ds.txt、hilog、svc-*.log 等）

### 关键工具命令
```bash
# 4. 分析 bbox panic
adb shell "su --no-pty -c 'ls -lt /data/log/bbox | head'"
# 5. 实验室常用
adb shell "su --no-pty -c 'chmod 755 /data/local/tmp/h7lab; /data/local/tmp/h7lab up'"
adb shell "su --no-pty -c '/data/local/tmp/h7lab exec /system/bin/sh -c \"id; ls /\"'"
adb shell "su --no-pty -c '/data/local/tmp/h7lab spawn samgr /system/bin/samgr; sleep 3; /data/local/tmp/h7lab ps'"
adb shell "su --no-pty -c '/data/local/tmp/h7lab tail samgr 100 | grep -v HiLogBase'"
# 6. 恢复原厂（recovery 线）
powershell -File work/flash-session/restore_recovery.ps1
```

---

## 11. 关键数字/哈希/指标（防止信息丢失）

- H7 donor：HarmonyOS 7 (W10 / API?)，`/vendor` 布局含 `chipset-sdk-sp`（46 个 platformsdk symlink 目标，总 ~9.4MB）。
- platformsdk symlink 总数 86，其中 46 个指向 chipset-sdk-sp（这些需要影子化）。
- param 文件 mmap 尺寸：`param_selinux` 81920 bytes、`param_sec_dac` 2097152 bytes → 稀疏文件至少 3MiB。
- libselinux patch 偏移：security_getenforce file 0x1441c、is_selinux_enabled file 0x13bc4（`vaddr-0x1000` 规则）。
- H7 init 日志关键行：`boot stage: init finish.`、`LoadSelinuxPolicy`、`main, load_policy success.`、`bootfail: func: process_panic_event`、`Kickdog:open /proc/sys/hguard/user_list fail`。
- lab 资源：overlay upper tmpfs 512m；dev tmpfs 128m；param 文件 32 个（4 组 × 8）；seed 清单 52 个文件。
- 设备当前：Android uptime 900s+（22:3x），无 panic；lab 已 down。
- WSL：清理前 35G used / VHDX 36.7GB；清理内核 build 目录等后 16G used；
  由于该 VHDX 不支持 set-sparse、且当前会话非管理员（Optimize-VHD/diskpart 不可用），
  采用 **export/unregister/import** 重建：VHDX 36.7GB → **15.54GB**，新 distro 路径
  `C:\Users\LOCAL_USER\AppData\Local\wsl\Ubuntu2026`，旧 GUID 目录已删；备份 tar
  `D:\wsl-backup\ubuntu-20261114.tar`（14.49GB，确认无误后可删）。


---

## 12. 未验证的猜想/风险（明确区分）

**已验证的事实**：erofs symlink 触发复位（ds124）、overlay-upper 影子化有效（ds127）、render 可初始化并设 bootevent（ds128）、HDF dev_mgr 缺失（ds131）、bbox 中 sysrq crash 与 erofs BUG（2026-11-14）、libselinux patch 让 init 过 load_policy、fake sysrq 阻止内核 panic、init param service 让 samgr/hdf 存活。

**未验证/需下一轮确认**：
1. bootfail 的具体判定条件（misc/partition 读失败？bootevent 超时？）——目前只有现象；
2. H7 param socket 协议与 bootevent 名单（需要读 donor cfg + 实测 param set）；
3. composer/allocator 在 DBY 上能否用 fake HDF 节点跑起来；
4. render 在 lab 里（有 samgr/param 后）行为是否与 recovery 不同（上次 abort 未跑完）；
5. H7 EGL 是否有任何 CPU fallback（历史结论：无 llvmpipe/SwiftShader；Mesa zink→Vulkan；需自建）；
6. traced init 的 loader 失败是否只是 pid ns 下 ptrace 的 interact 问题（可绕开：只 trace 普通服务）；
7. fake selinuxfs 是否完全无效（libselinux statfs 判断）——已在 init load_policy 路线绕过，但其他组件可能仍用；
8. HDF fake `/dev/dev_mgr` 的可行性/成本；
9. 把 lab 验证的规避搬回 recovery 候选后，H7 init 在 recovery 里是否也会走到 load_policy success（fake sysrq 同样有效？）。

---

## 13. 下一步行动清单（建议顺序）

1. **修 fake cmdline 时序 + 验证 boot_detector_enable=0**；尝试让 init 跳过 bootfail（最高性价比）。
2. 若 bootfail 仍触发：用 ptrace/trace（不跨 pid ns 的简单模式）或 patch init 定位 bootfail 判定点；备选 patch `/bin/init` 中 `boot_detector_init` 相关逻辑。
3. 跑通 init 后：观察服务链（samgr/hilogd/hdf…）；把 composer/allocator/render 逐个拉起并记录退出码/日志。
4. 服务链卡在 HDF 时：评估 fake dev_mgr 或绕过 HDF 的 display 路径（DBY VDI）。
5. 同时把已验证规避（symlink 影子化 + patched libselinux + stubs + fake sysrq + fake cmdline）整合进新的 recovery_ramdisk 候选，做一次实机验证（预算内）。
6. 中期：真实 H7 UI 需要显示+GPU 兼容层；尽早评估 SwiftShader/lavapipe 自建或自写 EGL shim 的工作量。
7. 工程化：P2 批量 supervisor（recovery 环境）；P3 USB NCM/hdc 持久通道（可大幅提速长期调试）。

---

## 14. 报告索引（本仓库内相关文档）

- 可行性研究：`outputs/reports/H7-ITERATION-FEASIBILITY-20261114.md`
- 实验室交付：`outputs/reports/H7-LAB-P1-20261114.md`、`H7-LAB-P1.1-20261114.md`
- 最近三轮：`H7-ROUND37-20261114-2245.md`、`H7-ROUND38-20261114-2225.md`、`H7-ROUND39-20261114-2245.md`
- 早前 recovery 里程碑：`H7-ROUND53/54/55/56`（render 稳定/初始化、HDF 阻塞）
- 自绘 OOBE：`outputs/candidate-final/`（镜像+文档+截图）
- 历史轮次：`outputs/reports/H7-ROUND6..56-*.md`（约 60 份）
