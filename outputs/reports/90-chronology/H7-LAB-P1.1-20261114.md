> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# P1.1 进展报告：实验室可 boot H7 init（实时日志），卡点收敛到 init 的 SELinux policy 加载

日期：2026-11-14
目标：为「真实 H7 渲染线」提供实时调试平台，并尝试在 Android 侧的实验室里启动完整 H7 init 环境。

## 1. 本轮完成的平台能力（全部 0 刷机、0 分区写入）

`work/h7lab` 新增/修复：
| 能力 | 说明 |
|---|---|
| `h7lab trace <cmd>` | 用 ptrace 逐 syscall 抓取 lab 内 H7 程序；遇 SIGBUS/SIGSEGV 时自动解析 **si_addr + 对应 /proc/pid/maps 行**（本轮靠它定位到 samgr SIGBUS 的具体文件） |
| `h7lab init` | 在 lab 内新建 pid namespace，以 **PID1** 启动 H7 `/bin/init --second-stage`；把 `/dev/kmsg` 换成 FIFO 并把 init 全部日志实时落盘 `/data/h7-lab/logs/h7-kmsg.log` |
| 假 `/proc/cmdline` | 给 H7 init 一个 `selinux=permissive` 的伪造 cmdline（Android 正常启动是 enforcing，recovery 是 permissive） |
| 假 selinuxfs | 在 lab 的 `/sys/fs/selinux` 挂 tmpfs 并提供 enforce=0 等最小文件（不触碰 Android 真 selinuxfs） |
| param workspace | `/dev/__parameters__/<selinux-label>/param_*` 稀疏 3MiB 文件（samgr mmap 这些文件；空文件会 SIGBUS） |
| 递归 seed | 把 PC 侧预生成的 overlay-upper 种子（含 46 个 platformsdk 真实 .so + recovery 线的 5 个 bootfail/policy stub）复制进 tmpfs upper |
| 诊断修复 | `ftruncate` 系统调用号（46）、FIFO reader 不继承 adb stdio（否则 adb 挂起）、stub seed 的 mkdir 顺序等 |

## 2. 关键实测结果

1. **H7 init 在 Android 内的实验室中成功启动并跑完大段初始化**（kmsg 实拍）：
   - 加载 init autorun 模块、prop_bridge/prop_migrate、checkpoint、quickfix、kickdog、param service 等；
   - `InitParamService pipe: /dev/unix/socket/paramservice` ← **param service 真的起来了**（这正是 samgr 需要的）；
   - `Parse group config /system/etc/device.boot.group.cfg`；`boot stage: init finish.`；
   - 最后停在：`LoadSelinuxPolicy ... Access file /proc/dsmm/developer failed / Found precompiled policy ... / Security getenforce failed / main, load_policy failed.`，随后 init 退出（本轮未再触发 Android 重启）。
2. **samgr 在 lab 的退出原因被逐 syscall 定位**：
   - 早期：SIGBUS at `param_selinux` 映射（空文件导致）→ 用 ftruncate 稀疏文件修复；
   - 之后：循环 openat `/dev/__parameters__/param_sec_dac`（2 MiB mmap）与 `/dev/__parameters__/<label>/`，等待 param service 就绪——证明 samgr 依赖 init 的 param service，而不是自身崩溃。
3. **Android 稳定性**：本轮数十次 up/down/exec/trace/init 操作后 Android 持续运行（uptime 持续增长，无重启）；唯一一次重启发生在早前 stubs 未生效、init load_policy 失败路径上。

## 3. 当前卡点（明确、可解）

H7 init 的 `loadSelinuxPolicy` 在 Android 内核环境下必然失败（Android 已加载自己的 SELinux policy；H7 的 libselinux 又要求真正的 selinuxfs 挂载，假 tmpfs 会被 statfs 识别为非 selinuxfs）。失败后 init 选择退出。

下一步（按优先级）：
1. **二进制 patch H7 init**（放在 overlay upper，不刷分区）：把 `loadSelinuxPolicy` 的失败分支/返回值改为成功（`mov w0,#0; ret` 或 NOP 掉失败跳转），让 init 继续执行 service 启动；
2. 若 patch 困难：用 `h7lab trace` 跟踪 init 的 `getenforce` 调用，确认其判断依据，再构造能让它判为 permissive 的环境；
3. init 跑通后：`h7lab ps` 应能看到 init 启动的 samgr/hilogd/hdf 等；再用现有 trace/日志工具逐服务调试，最终接 render/composer。

## 4. 文件与产物
- `work/h7lab/h7lab.c`（~60KB 源码）、`build.sh`、`lab-upper.tar`、`run-lab.ps1`、`README.md`
- 本轮补丁脚本：`patch6..16.sh`、`build_upper2.sh`
- 设备日志：`/data/h7-lab/logs/{lab-boot.log,h7-kmsg.log,h7-init.out}`，可随时 adb 拉取
- 抓包示例：`outputs/lab-p1/trace-samgr.log`（samgr 逐 syscall）

## 5. 结论
P1.1 目标（在实验室里跑起 H7 init + 实时日志）**基本达成**：init 已能启动并走到 SELinux policy 阶段，日志/追踪链路完整。剩余卡点是 init 的 policy 加载，属单点问题，可继续用同一套实验台秒级迭代（无需再刷 recovery）。
