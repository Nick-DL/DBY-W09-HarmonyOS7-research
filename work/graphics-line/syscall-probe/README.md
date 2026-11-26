# render_service syscall 探针（LD_PRELOAD，G2 图形线攻关）

**目标**：H7 供体用户空间跑在 DBY-W09 上时，`render_service` 启动后 2~6s 触发设备复位
（AP_S_PANIC；loglevel=0 + pstore 不可用导致抓不到 panic 文本）。本探针以 LD_PRELOAD 注入
render_service，把**复位前最后的设备 open / ioctl / mmap / stat / access 调用**逐行追加到
`/cache/h7-bringup/render-syscall.log`，复位后从 cache 分区取回日志，用它锁定触发内核 panic
的具体设备/ioctl 调用。

产物目录：`work/graphics-line/syscall-probe/`（本目录）。全部离线构建与验证，未接触实机。

---

## 1. 产物清单

| 文件 | 说明 | sha256 |
|---|---|---|
| `librtrace.so` | **实机注入用探针**（aarch64 freestanding，无 DT_NEEDED / 无 UND 符号） | `72dbc015566049f7bc82faa1385d4d22e56a707f20b8db283d1089d50f393465` |
| `render_launcher` | 可选 fallback 静态 launcher（LD_PRELOAD 无效时替换 render_service，见 §4-C） | `92a6040487dca9695346850cf4d1ca45790b6d7f89a852809858373bec3d69c3` |
| `render_probe.c` | 探针源码（freestanding，raw aarch64 syscall） | `e713d83b669b9b1951cf10e219bc3af7de360311d4b7faa0ca25fc1d3cd2cd38` |
| `analyze_render_syscalls.py` | 日志解析/分析脚本（最后 N 条、ioctl 汇总、候选触发点） | `411989b6ce60432466ac113931df50b8b44dcd3a894a15d731b7bd748e2536e2` |
| `render_launcher.c` / `build_launcher.sh` | fallback launcher 源码/构建 | — |
| `build_probe.sh` / `verify_so.sh` | 构建 + ELF 自检（musl 可加载性） | — |
| `sample/render-syscall.qemu-sample.log` | qemu 离线验证产出的真实日志样本（300 行） | — |
| `tests/` | 离线验证脚本（qemu 功能自测、全流程 validate_all.sh） | — |
| `inject/` | 三种注入方式的具体 patch 说明 | — |

> 说明：`work/graphics-line/lead-render-trace/librender_trace.so` 是 Lead 的初版探针；
> 本目录是增强独立实现（线程安全 fd 表、按类限速、fstat 噪音开关、stat/access/mprotect/dup、
> 以及 libc `syscall()` 直调路径拦截），不依赖、不覆盖 lead 的产物。

## 2. 探针设计要点

- **完全 freestanding**：不依赖 musl/libc，全部用 raw `svc #0`（`openat/write/ioctl/mmap/...`）。
  因此可以安全注入任意 H7 动态服务，不受 libc 版本/符号版本影响；`readelf` 已确认
  **无 DT_NEEDED、无 undefined 符号、无 TEXTREL、无 TLS**，动态段只有 1 个
  `R_AARCH64_RELATIVE`（constructor 指针），musl ldso 可直接加载。
- **不可重入**：所有 hook 内只调 raw syscall + 本地格式化函数，绝不回调 libc；写日志用
  raw `write`（`O_APPEND`，每行一次 write）。
- **hook 列表**：
  `open/open64/openat/openat64/__open_2/__openat_2`、`ioctl`、
  `access/faccessat/faccessat2`、`stat/lstat/fstat/fstatat/newfstatat/statx`（含 64 变体）、
  `mmap/mprotect`、`close`（维护 fd 表）、`dup/dup3`、以及 libc `syscall(long,...)`
  直调包装（拦截 `syscall(SYS_ioctl/SYS_openat/SYS_mmap/SYS_mprotect,...)` 这类绕过符号的调用）。
- **fd→path 表**：open 成功即登记 fd 对应路径，ioctl/mmap/stat 行会带上 `P=<设备路径>`
  （如 `P=/dev/mali0`）。用 trylock 保护，拿不到锁时只跳过表更新，不阻塞、不死锁。
- **单行格式**（key=value，值可含空格）：
  ```
  t=<monotonic_ms> p=<pid> T=<tid> C=<comm> F=<func> ...字段... [r=<ret>] [e=<errno>]
  ```
  例：
  ```
  t=1234 p=512 T=513 C=render_service F=open P=/dev/mali0 fl=0x80002 r=3
  t=1235 p=512 T=513 C=render_service F=ioctl fd=3 req=0xc0406400 dir=3 ty=0x64 nr=0 sz=64 arg=0x7ff P=/dev/mali0 r=0
  t=1236 p=512 T=513 C=render_service F=mmap len=0x1000 prot=0x3 fl=0x2 fd=3 off=0x0 P=/dev/mali0 r=0x7f0000
  ```
  `req` 附带 asm-generic `_IOC` 解码（dir/type/nr/size），便于对照 `linux/drm.h`、mali/kgsl 的
  ioctl 定义。
  `F=L` 是探针加载自检行（见 §6 判定）。
- **目标进程过滤**：默认只对 comm 或 cmdline 含 `render_service` 的进程生效
  （`RTRACE_TARGET` 可改）；其它服务只承担一次 constructor 检查，不产生日志。
- **限速/上限**：每类调用每秒上限默认 open=200、ioctl=200、mmap=150、stat=60、access=60、
  misc=60、mprotect=100、dup=60（总速率约 890 行/s），可用 `RTRACE_RATE` 统一覆盖；
  总行数上限默认 300000（约 60~80MB），可用 `RTRACE_MAX_LINES` 调整。
- **持久化**：默认每 300ms `fsync` 一次（`RTRACE_FSYNC_MS` 可调）；硬复位最坏会丢最后
  约 0~300ms 的行（cache 是 ext4，正常写回可保留），需要更紧可设 100。
- **fstat 默认不记录**（libc/loader 的 fstat 噪音很大），需要时 `RTRACE_LOG_FSTAT=1`。
- **fallback 日志路径**：`/cache/h7-bringup/render-syscall.log` → `/cache/render-syscall.log`
  → `/tmp/render-syscall.log`。

环境变量（进程启动时读取；都写在 `execve` 的 envp 里即可被 render_service 继承）：

| 变量 | 默认 | 说明 |
|---|---|---|
| `RTRACE_TARGET` | `render_service` | comm/cmdline 子串匹配，逗号分隔多个；空=所有动态进程 |
| `RTRACE_ENABLE` | `1` | `0` 关闭 |
| `RTRACE_LOG` | 空 | 覆盖日志绝对路径（chroot 内路径） |
| `RTRACE_RATE` | 200 | 每类每秒上限（覆盖全部分类） |
| `RTRACE_MAX_LINES` | 300000 | 总行数上限 |
| `RTRACE_FSYNC_MS` | 300 | 周期 fsync，0 关闭 |
| `RTRACE_LOG_FSTAT` | 0 | `1` 记录 fstat |
| `RTRACE_DEBUG` | 0 | `1` 时未命中目标也写一条 L 行（仅供排查注入） |

## 3. 注入方式 A（首选）：init 环境变量 `LD_PRELOAD` 继承

当前 preinit（`h7_preinit_v62.c` 及 `harness-v2/build/.../h7_preinit_h7-cfgab.c`）exec H7 第二
阶段 init 时已经设置了：
```c
envp[2] = (char *)"LD_PRELOAD=/system/lib64/reboot_trap.so:/system/lib64/kick_pid1.so";
```
H7 init 是**静态**二进制（LD_PRELOAD 对它无效，符合预期），但它 fork/exec 的服务都是动态的，
会继承 env 并加载 preload。因此只需两步：

1. **把探针放进 chroot 根**：recovery ramdisk 里的 `/rdtrace.so` 在 chroot(`/usr`) 之后不可见，
   必须在 chroot 前复制进 overlay 根（例如 `/usr/rdtrace.so`）：
   ```c
   /* 在 overlay 挂载到 /usr 之后、chroot 之前 */
   copy_file("/rdtrace.so", "/usr/rdtrace.so");   /* preinit 已有 copy_file() 辅助函数 */
   ```
2. **在 envp 里追加**（注意 envp 数组大小够用）：
   ```c
   envp[2] = (char *)"LD_PRELOAD=/system/lib64/reboot_trap.so:/system/lib64/kick_pid1.so:/rdtrace.so";
   envp[3] = (char *)"RTRACE_TARGET=render_service";
   envp[4] = (char *)"RTRACE_FSYNC_MS=200";
   envp[5] = 0;
   ```
3. 确认 `/cache/h7-bringup/` 目录存在（当前 wrapper 的 logger 等已使用该目录；preinit 里
   `mkdir /mnt/cache/h7-bringup` 即可，chroot 后对应 `/cache/h7-bringup`）。

优点：不改任何 H7 cfg；一次注入覆盖 render_service 及其 fork 出来的子进程。
风险：所有动态服务都会加载这个 inert 探针（只在 constructor 做一次 comm/cmdline 匹配，
不命中就直接放行），开销可忽略；若某服务自身也用 `LD_PRELOAD` 字符串处理需留意。

## 4. 注入方式 B/C（LD_PRELOAD 失效时）

### B. 在 overlay 的 `graphic.cfg` 里给 render_service 加 `"env"`

H7 的 service 解析器支持 `env` 字段（源码字符串 `Failed to get env for service %s`）。
把 `/system/etc/init/graphic.cfg` 复制到 overlay upper 并在 `render_service` 服务对象里插入：
```json
"env" : ["LD_PRELOAD=/rdtrace.so"],
```
位置示例（插在 `"path"` 行后）：
```json
"name" : "render_service",
"path" : ["/system/bin/render_service"],
"env" : ["LD_PRELOAD=/rdtrace.so"],
"critical" : [1, 5, 60],
```
注意：该 cfg 必须写到 overlay upper（`/mnt/ovl/upper/system/etc/init/graphic.cfg`），
且保持 JSON 合法；改完用 `python3 -c "import json;json.load(open(...))"` 校验。
（具体 patch 见 `inject/02-graphic-cfg-env.md`。）

### C. fallback launcher（LD_PRELOAD 被 AT_SECURE/静态链接绕过时）

判断方法（在实机/镜像里执行）：
1. 日志里**没有** `F=L` 行（尤其是 log 文件存在但只有其他服务记录）→ 探针没进 render 进程；
2. `readelf -d /system/bin/render_service | grep NEEDED` 为空 → 静态链接（LD_PRELOAD 永远无效）；
3. `ls -l /system/bin/render_service` 有 setuid 位，或 `getcap` 有 file capabilities
   → AT_SECURE，动态链接器会忽略 LD_PRELOAD（H7 供体该文件是 0755 root、无 file caps，
   正常情况不会触发；uid `graphics` 是 init fork 后 setuid，不触发 AT_SECURE）。

使用 `render_launcher`（静态、无 libc）：
1. 把原二进制复制进 overlay upper 的新路径：`/system/bin/render_service.real`
   （overlay 里新文件即可，不影响 lower）；
2. 把 `render_launcher` 放到 overlay upper 的 `/system/bin/render_service`（同名文件覆盖 lower）；
3. launcher 会设置 `LD_PRELOAD=/rdtrace.so` 后 `execve("/system/bin/render_service.real", argv, envp)`。
4. **SELinux 注意**：init 在 exec 前对 render_service 设置 `secon = u:r:render_service:s0`，
   overlay upper(tmpfs) 文件标签可能不被该域允许执行；若 exec 返回 EACCES/EPERM，需要在
   preinit 里给 overlay 文件设置与供体 `/system/bin/render_service` 相同的 `security.selinux`
   标签（用 `lsetxattr`，先离线读取供体文件的 xattr 值；标签名通常形如
   `u:object_r:render_service_exec:s0`，以实际策略为准）。
5. 该方式已验证可离线构建（`render_launcher` 1896B 静态 ELF），未在实机验证 SELinux 标签。

### 其它兜底（若静态且无法改文件）
- **ptrace tracer**：preinit fork 一个 tracer，按 comm 发现 render_service 后 `PTRACE_SEIZE`
  + `PTRACE_O_TRACESYSGOOD`，记录 syscall 前后寄存器（x8 为 syscall 号）；缺点：poll 有窗口
  丢失风险、单步开销大，2~6s 窗口内可能截不完，但可作为最后手段。
- **ftrace/kprobe + live reader**：若 DBY 4.19 内核开了 `CONFIG_KPROBE_EVENTS`/`CONFIG_FTRACE`，
  preinit 启动一个持续读 `trace_pipe` 并把内容写入 `/cache` 的进程，同时配置
  `kprobe_events`（对 `__arm64_sys_ioctl/__arm64_sys_openat` 等）并只过滤 comm=render_service；
  内核 ring 因 panic 丢失前由 reader 落盘，可与本探针互补。检查方法：
  `zcat /proc/config.gz | grep -E 'KPROBE_EVENTS|FTRACE|FUNCTION_TRACER'` 或看
  `/sys/kernel/debug/tracing/available_filter_functions`。

## 5. 实机验证计划（Lead 执行）

1. **打镜像**：recovery-ramdisk 里加入 `/rdtrace.so`（即本目录 `librtrace.so`），preinit 按
   §3/A 修改（复制到 `/usr/rdtrace.so` + envp 追加）；如选 B/C 按 §4 修改。
2. **确保日志目录**：`/mnt/cache/h7-bringup/` 在 wrapper 里已存在；确认 cache 分区有 ≥100MB 空闲。
3. **启动**：让 init 进入正常 H7 流程并启动 render_service（现有 ds68/ds69 流程即可）。
4. **等待复位**：render_service 崩溃 → 设备复位（2~6s 窗口）。
5. **取日志**（复位后回到 recovery/adb 可用状态）：
   ```bash
   adb pull /cache/h7-bringup/render-syscall.log
   # 或从 recovery 挂载 cache 分区后取
   ```
6. **分析**：
   ```bash
   python3 analyze_render_syscalls.py render-syscall.log \
       --last 300 --window-ms 2000 --out render-report.md
   ```
   先看 §报告中的“加载自检”和“最后 N 条事件”，重点：
   - `F=L` 行是否出现（判定注入是否成功）；
   - 最后 open 的设备路径（尤其 `/dev/mali0`、`/dev/dri/*`、`/dev/dma_heap/*`、`/dev/dpu*`、
     `/dev/kgsl-3d0`、`/dev/binder`）；
   - 最后 ioctl 的 `req`（dir/type/nr/size），按上述路径对照内核/H7 头文件；
   - mmap 的 `prot/flags`（尤其对设备 fd 的 `PROT_READ|PROT_WRITE` 映射）。
7. **判定矩阵**：

| 现象 | 结论/下一步 |
|---|---|
| 有 `F=L` 且 comm=render_service，且其后有大量 open/ioctl | 注入成功，直接分析最后事件 |
| 有 `F=L` 但日志在 render 启动前就停止 | render 可能在 fork/exec 前崩溃，或日志目录写失败（看 fallback 路径） |
| 完全没有 `F=L` | LD_PRELOAD 未生效：查 env 继承、AT_SECURE/静态（§4 判断），改用 B/C |
| 日志只有启动 loader 的 open，没有设备 open | render_service 在触及设备前就 panic/退出，把最后 100 行贴回即可 |

## 6. 分析脚本用法

```bash
# 默认：自动过滤 comm=render_service，显示最后 200 条、最后 2000ms 窗口、ioctl/设备汇总
python3 analyze_render_syscalls.py render-syscall.log

# 指定 pid 与更长窗口，并输出 markdown 报告
python3 analyze_render_syscalls.py render-syscall.log --pid 512 --last 500 \
    --window-ms 3000 --out render-report.md

# 输出 JSON 摘要（记录数/时间范围/进程分布/调用类型计数）
python3 analyze_render_syscalls.py render-syscall.log --json summary.json

# 解析器自检（无日志也能跑）
python3 analyze_render_syscalls.py --self-test
```
报告包含：概览、最后 N 条事件表、最后窗口全部事件、ioctl 汇总（fd 路径+request 归并）、
设备 open 汇总、复位前候选触发点（最后一次 open/ioctl/mmap、GPU/DRM/DMA 相关调用、
最大事件空档、下一步建议）。`--comm '*'` 可关闭过滤（例如 qemu 样本里 comm 是 qemu-aarch64）。

## 7. 离线验证结果（已 PASS，可复跑）

环境：WSL Ubuntu + clang 21/lld + qemu-aarch64 10.2.1 + 供体 `system.img` 挂在
`/var/tmp/w10sys`。复跑：`bash tests/validate_all.sh`。

1. `build_probe.sh` + `verify_so.sh`：aarch64 shared object，无 DT_NEEDED、无 UND、
   无 TLS、无 TEXTREL，仅 1 个 `R_AARCH64_RELATIVE`（constructor）→ musl ldso 可加载：
   `VERDICT: PASS`。
2. **真实 H7 musl + 真实 H7 `render_service` 在 qemu 下加载探针**：constructor 执行，
   产出 2956~4230 行日志（含 `F=L`、open/mmap/access/stat 全链路，fd 路径正确）；
   qemu 环境缺少 /dev 设备，render_service 最终在设备探测阶段失败（qemu 退出 139/timeout），
   但探针在失败前完整记录了其 loader/dlopen 行为。
3. **ioctl hook 功能验证**：用 H7 musl libc 编译的 aarch64 动态 payload（走 musl crt
   `__libc_start_main`），调用 `ioctl(0xdeadbeef)`、`ioctl(0xc0406400)`、`syscall(29,...)`，
   日志中 3 条 ioctl 全部命中，`_IOC` 解码正确（如 `0xc0406400 → dir=3 ty=0x64 nr=0 sz=64`），
   `syscall(29)` 直调路径也被拦截：`SELFTEST: PASS`。
4. **分析脚本**：内置解析自检 + 对 qemu 真实日志出报告通过（0 非法行、ioctl/设备汇总/候选
   触发点均正常输出）。

> qemu 只能证明“探针加载/钩子/日志/分析”链路正确；**实机复位前最后操作**必须按 §5 实跑获取。

## 8. 限制与注意事项

1. **最后 ≤fsync 间隔的行可能丢失**：硬复位前最多丢 ~300ms（可把 `RTRACE_FSYNC_MS` 调小）。
2. **限速会丢行**：默认上限优先保 ioctl/open；若怀疑关键调用被限速，把 `RTRACE_RATE` 调大
   （如 1000）并观察总行数上限。
3. **`syscall()` 直调包装**：如果某库连 `syscall` 符号也绕过（内联 svc），探针无法拦截；
   但 H7 用户态常规实现走 libc 符号或 syscall()。
4. **不要用 `LD_PRELOAD` 注入 init_early**（H7 `init_early`/`init` 是静态的，会被忽略，
   已由 task-6 结论印证）。
5. **日志目录**必须在 chroot 内可见（`/cache` 已 bind 到 `/mnt/cache`）；否则回退到 `/tmp`
   （tmpfs，复位后丢失，仅用于现场调试）。
6. 探针加载到所有动态服务时，其它服务会多一次 constructor（读 /proc/self/comm、cmdline、
   environ）开销；未命中即全部 hook 直接透传，无日志写入。
7. 若 render_service 是多进程（fork 子进程 exec 别的二进制），子进程的 cmdline 会变；
   可把 `RTRACE_TARGET` 扩成逗号列表（如 `render_service,render_service_sub`）。

## 9. 故障排查

| 症状 | 检查 |
|---|---|
| 没有日志文件 | env 是否真的传到 render_service（`cat /proc/<pid>/environ \| tr '\0' '\n' \| grep RTRACE`）；`librtrace.so` 是否复制到 chroot 根（`/rdtrace.so` 在 chroot 后是否存在）；`/cache/h7-bringup` 是否可写 |
| 有日志但无 render 记录 | 看 log 里有没有其它进程的 `F=L`（说明 preload 生效但 target 不匹配）；确认 `RTRACE_TARGET` 与 comm/cmdline 一致（cpu 限制 comm 15 字符） |
| 有 `F=L` 立即结束 | render_service 在极早期崩溃；看 `/tmp` 或次选路径；检查 SELinux AVC（`dmesg \| grep avc`） |
| `ioctl` 行没有 fd 路径 | open 时 fd 表更新失败（锁竞争）或 fd 由 `dup` 产生；用 `RTRACE_LOG_FSTAT=1`/增开 dup 记录辅助；或看相邻 open 行推断 |
| 设备路径被截断 | 路径字段上限 160B（PATHMAX），超长路径会截断；按前缀判断即可 |

## 10. 复现/构建命令

```bash
# 构建探针（WSL）
bash build_probe.sh        # -> librtrace.so
bash verify_so.sh          # ELF 自检，期望 VERDICT: PASS

# 构建 fallback launcher（可选）
bash build_launcher.sh     # -> render_launcher (aarch64 static)

# 全流程离线验证（需要 qemu-aarch64 + 供体 system.img 挂在 /var/tmp/w10sys）
bash tests/validate_all.sh

# 分析日志
python3 analyze_render_syscalls.py <render-syscall.log> --last 300 --window-ms 2000
```

## 11. 候选 panic 触发点对照表（分析时优先看）

| 设备/接口 | 典型调用 | 备注 |
|---|---|---|
| `/dev/mali0` | ioctl（mali kbase 命令流）、mmap | H7 用 Kirin Maleoon GPU；DBY 为 Adreno，**驱动/ioctl 语义可能完全不同** |
| `/dev/dri/card*`、`/dev/dri/renderD*` | DRM ioctl（`ty=0x64`）+ mmap | 若 H7 composer 走 Kirin DRM，DBY 没有对应节点 |
| `/dev/dma_heap/*` | DMA_HEAP ioctl（`ty=0x64`） | H7 用 dma-buf heaps；DBY 4.19 可能只有 ION |
| `/dev/dpu_cmdlist` 等 Kirin 节点 | ioctl | 内核无此驱动 → ENODEV/ENOTTY，一般不会 panic，但若误映射/写寄存器可能 |
| `/dev/binder`、`/dev/binderfs/*` | BINDER_WRITE_READ ioctl | DBY 有 binder，但 H7 协议/版本可能不同 |
| `/dev/kgsl-3d0` | KGSL ioctl | DBY Adreno 有；H7 用户态不会访问，出现即异常 |

报告里的 ioctl `req` 解码：`dir/ty/nr/sz` 可直接对照 `linux/include/uapi/drm/drm.h`、
`linux/include/uapi/linux/dma-heap.h`、mali kbase 头文件；把最后 5~10 条 ioctl 及对应
`P=` 路径贴给内核线即可定位。
