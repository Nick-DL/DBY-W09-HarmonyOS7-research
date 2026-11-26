# R1 内核侧取证补丁：ftrace/uprobe 跟踪 render syscalls（task-24）

作者：kernel-patcher。日期：2026-11-08。**离线产出，未碰实机，未修改 work/boot-image。**
Lead 把本目录内容应用到 preinit（当前 v88）→ 构建 v89 镜像 → 1–2 次实机即可拿到 render 复位前的最后内核窗口。

## 0. 为什么必须走内核侧（已核实）

- ds95/ds96：render 子进程执行到 `execve(render_service)` 后立即复位（AP_S_PANIC）；用户态
  `LD_PRELOAD` 探针（auditor librtrace.so，`rdtrace_bytes=45504` 已复制成功）**没有被加载** →
  典型 `AT_SECURE`（H7 render_service 可能带 file cap / secure-exec），musl 会忽略 LD_PRELOAD。
  内核 uprobe 与进程环境、AT_SECURE 完全无关，因此是唯一可靠的 syscall 取证点。

## 1. DBY 4.19 实际能力（来自设备 `/proc/config.gz` + 运行内核 kallsyms，证据 `evidence/00-recon.txt`）

| 内核设施 | DBY 状态 | 对本任务含义 |
|---|---|---|
| `CONFIG_FTRACE=y` + `CONFIG_EVENT_TRACING=y` + `CONFIG_TRACEPOINTS=y` + `CONFIG_DEBUG_FS=y` | ✅ | tracefs / trace_pipe / trace_marker / 事件框架全部可用 |
| `CONFIG_FTRACE_SYSCALLS` | ❌ **n** | **没有** `events/syscalls/sys_enter_*`，也没有 raw_syscalls 事件 |
| `CONFIG_FUNCTION_TRACER` / `FUNCTION_GRAPH` | ❌ **n** | 不能用 function/function_graph tracer |
| `CONFIG_KPROBES` / kprobe_events | ❌ **未编译**（kallsyms 无 `register_kprobe`） | 方案 B（kprobe）**不可用**，见 `patch/kprobe-fallback.md` |
| `CONFIG_UPROBES=y` + `CONFIG_UPROBE_EVENTS=y` | ✅ | **方案 A：用户态函数 uprobe** —— 在 musl libc 的 ioctl/openat/mmap/write/syscall 入口取寄存器参数，等价于 syscall 跟踪 |
| `CONFIG_STACKTRACE=y` | ✅ | 事件可附 stacktrace（本补丁暂未启用，属 Test2 增强项） |
| `CONFIG_PSTORE` / `CONFIG_RAMOOPS` | ❌ n | 无 pstore/ramoops，panic 文本无法留存；只能靠 **fsync 到 /cache** 的轮转文件保留最后窗口 |
| `ftrace_dump_on_oops` 符号 | ✅ | 本补丁写 `/proc/sys/kernel/ftrace_dump_on_oops=1`（console 被 loglevel=0 压掉也留着） |
| `/dev/kmsg` 可读 | ✅（preinit root） | 额外 dumper 把 kmsg 流式写盘，抓 Oops/BUG/SDE 错误行 |

## 2. 方案总览（方案 A = uprobe 主方案）

```
preinit (v89)
 ├─ ftrace_probe_init()            # /usr、/usr/vendor 挂载之后、render launcher 之前
 │   ├─ mount debugfs/tracefs -> /sys/kernel/debug/tracing（或 /sys/kernel/tracing）
 │   ├─ buffer_size_kb=8192, trace_clock=mono, 清 trace
 │   ├─ 注册 uprobe：libc(ioctl/openat/open/mmap/write/syscall)
 │   │            + libEGL(eglInitialize/eglCreateContext/eglMakeCurrent/eglSwapBuffers)
 │   │            + libmaleoon(eglInitialize/eglCreateContext/vk_icdNegotiate...)
 │   ├─ 启动 dumper 子进程 A：trace_pipe -> /cache/h7-bringup/ftrace-last.txt（fsync + 2.5MB/25k 行轮转 .1）
 │   └─ 启动 dumper 子进程 B：/dev/kmsg  -> /cache/h7-bringup/kmsg-tail.txt（fsync + 轮转）
 ├─ render launcher: fork() -> 父：ftrace_probe_attach(child_pid)  # 写每个事件的 filter common_pid==pid，
 │                                              清 buffer，tracing_on=1
 │                    子：sleep 20s（老逻辑）-> chroot -> execve(render_service)  # 20s 窗口足够
 └─ chroot/exec H7 init（dumper 子进程在 fork 时已继承 initramfs root，继续工作）
```

render 子进程 exec 后一旦调用 libc ioctl/openat/mmap，就会产生 uprobe 事件 → trace_pipe →
dumper fsync 到 `/cache/h7-bringup/ftrace-last.txt` → **复位后文件仍在**。
同时 `events/sched/sched_process_exec/exit`、`events/signal/signal_generate`（存在则启用）用于区分
“内核 panic” vs “用户态被信号杀死后 H7 自行重启”。`raw_syscalls/sys_enter` 若意外存在（`FTRACE_SYSCALLS=n` 时通常没有）
也会被自动启用，作为额外信息。

## 3. 交付文件

| 文件 | 用途 |
|---|---|
| `patch/ftrace_probe_section.h` | **可直接 include 的 C 段**（freestanding、raw syscalls、`ft_*` 前缀避免命名冲突）；已用 clang 交叉编译+ld 链接验证通过 |
| `patch/INTEGRATION-v88.md` | 在 `h7_preinit_v88.c` 的**精确插入位置**与 3 行调用代码 |
| `patch/uprobe-events.txt` | 注册到 `uprobe_events` 的完整命令行、offset 来源与 4.19 语法说明 |
| `patch/kprobe-fallback.md` | 方案 B（kprobe）为何不可用、若未来换内核的写法、方案 C（仅 kmsg/tracepoint）说明 |
| `analysis/parse_ftrace.py` | 解析 `ftrace-last.txt(.1)` + `kmsg-tail.txt`：按 pid/事件归类、解 ioctl 请求号、打印“复位前最后 N 条”、对照 task-20 panic 候选、输出 JSON |
| `experiments/TESTPLAN.md` | 1–2 次测试的执行步骤、采集命令、判定树、预期能拿到什么 |
| `scripts/00_recon.sh` / `01_uprobe_feasibility.sh` | 取证可复跑脚本（能力/偏移/preinit 插入点） |
| `scripts/02_compile_smoke.sh` | 主机侧编译+链接+offset 校验（输出 `evidence/02-compile-smoke.txt`：COMPILE_EXIT=0, LINK_EXIT=0, 所有 offset OK） |
| `evidence/00-recon.txt` / `01-uprobe-feasibility.txt` / `02-compile-smoke.txt` | 证据原文 |

## 4. 应用步骤（Lead 执行）

1. 把 `patch/ftrace_probe_section.h` 放到 `work/boot-image/h7/` 下；
2. 按 `patch/INTEGRATION-v88.md` 在 v88 复制件里加 1 个 `#include` + 3 处调用（不满足依赖时不需改别的）；
3. 用现有 `work/harness-v2/tools/build_probe_image.sh --tag ds97 --base <v89> --plan work/lead-analysis/plans/ds84.txt ...` 构建；
4. 刷 recovery_ramdisk → 跑 → 设备自动回 Android 后采集：
   ```powershell
   $adb='D:\Program Files\platform-tools\adb.exe'; $s='DEVICE_SERIAL_REDACTED'
   & $adb -s $s shell "su --no-pty -c 'ls -l /cache/h7-bringup/'"
   & $adb -s $s pull /cache/h7-bringup/ftrace-last.txt   work\graphics-line\ftrace-probe\collected\
   & $adb -s $s pull /cache/h7-bringup/ftrace-last.txt.1 work\graphics-line\ftrace-probe\collected\
   & $adb -s $s pull /cache/h7-bringup/kmsg-tail.txt     work\graphics-line\ftrace-probe\collected\
   & $adb -s $s pull /cache/h7-bringup/ftrace-probe-status.txt work\graphics-line\ftrace-probe\collected\
   python work\graphics-line\ftrace-probe\analysis\parse_ftrace.py work\graphics-line\ftrace-probe\collected
   ```
   （若 `su` 下 `/cache` 权限受限，可让 preinit 在退出前把文件复制到 `/data/h7-bringup/`；当前轮次里
   `/cache/h7-bringup` 已被多次成功 pull，应无问题。）

## 5. 1–2 次测试能拿到什么

**Test1（v89 + 本补丁，一次）预计拿到：**
1. `ftrace-probe-status.txt`：tracefs 挂载成功/失败、每个 uprobe 是否注册成功、dumper pid → 先证明取证链路本身是通的；
2. `ftrace-last.txt(+.1)`：render 复位前最后 **几十~几千条** libc 层事件：`ioctl(fd, req)` 请求号、`openat` 的 fd/指针/flags、
   `mmap` 的 len/prot/flags/fd、`write`；以及 `eglInitialize/eglCreateContext` 等 EGL 序列点 → **直接定位复位前最后一个 syscall 类别与 ioctl 号**；
3. `kmsg-tail.txt`：复位前内核日志尾部（是否出现 Oops/BUG/SDE underrun/msm_drm 错误/panic 行）→ **区分内核 panic 与用户态信号/看门狗**；
4. sched/signal 事件（若启用成功）：render 进程是 exit/被信号杀/还是内核直接崩。

**Test2（若 Test1 显示 uprobe 未生效或信息不够）**：按 TESTPLAN 的判定树做定向增强（在 libmaleoon/hvgr 路径、
`/dev/graphics/fb0`、`/dev/dri` 上加更多 uprobe / 用 stacktrace trigger / 对照 mask-maleoon 镜像跑一次），
预期可以回答“render 是在 Maleoon→hvgr0 失败路径、fb0 混用、还是 DBY VDI DRM 路径上触发内核崩”。

## 6. 风险与局限（务必知悉）

1. **无 kprobe / 无 syscall tracepoints**：uprobe 是本内核唯一内核级 syscall 观测手段；它抓的是 **libc 函数入口**，
   如果 render 直接发 `svc` 绕过 libc（极少见），只能靠 `ft_syscall` uprobe 或 sched/kmsg 事件兜底。
2. **fetch 限制**：4.19 trace_probe 没有 `ustring` 类型，`openat` 的路径字符串只能记录指针值（无法直接看路径）；
   ioctl 请求号/长度/参数寄存器是可靠的。kmsg 可补路径线索。
3. **最后几条事件可能丢失**：panic 时内核直接停 CPU，dumper 无法再 fsync；所以保留的是“最后一次成功 fsync 窗口”
   （每批 read 后都 fsync，通常 <100ms 窗口）。若想更稳可把 `options` 中 `irq-info` 关掉减体积，或把 dumper 写盘改成每条 fsync（当前是每批）。
4. **panic 文本不可见**：`loglevel=0` + 无 pstore；本补丁的 `ftrace_dump_on_oops` 只是兜底，看不到 console 也没有串口；
   真正的证据是 fsync 文件 + kmsg 尾巴。
5. **不改变行为**：补丁只读 tracefs / 写 trace 配置，不修改内核、不刷机、不碰 boot；recovery_ramdisk 回滚流程不变。
6. **如果 uprobe_events 写入被拒**：status 文件会记录每个 event 的返回值；TESTPLAN 提供 fallback（仅 sched/signal/kmsg 事件 +
   手动验证 uprobe 机制）。这取决于 erofs/overlay 是否允许 uprobe 注册（inode 正常即可）。

## 7. 证据与可复跑

- 编译/链接：`evidence/02-compile-smoke.txt`（`COMPILE_EXIT=0`, `LINK_EXIT=0`，全部 uprobe offset 校验 `OK`）；
- 能力矩阵：`evidence/00-recon.txt`（config + kallsyms）、`evidence/01-uprobe-feasibility.txt`（偏移/preinit 插入点）；
- 复跑：`bash scripts/00_recon.sh && bash scripts/01_uprobe_feasibility.sh && bash scripts/02_compile_smoke.sh`
