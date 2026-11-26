# 注入方式 C：fallback launcher（LD_PRELOAD 被 AT_SECURE / 静态链接绕过）

## 什么时候需要

先做判断（任一成立则选本方式）：

1. 日志里完全没有 render_service 的 `F=L` 行（探针没被加载）；
2. `readelf -d /system/bin/render_service | grep NEEDED` 为空 → **静态链接**，LD_PRELOAD 永远无效；
3. `ls -l /system/bin/render_service` 有 setuid 位，或 `getcap /system/bin/render_service`
   有 file capabilities → **AT_SECURE**，动态链接器会忽略 LD_PRELOAD；
4. 镜像/策略对 `LD_PRELOAD` 做了过滤（少见）。

> 供体 H7 render_service 是 PIE 动态、0755 root、无 file caps；其 uid=graphics 是 init
> fork 后 setuid 的结果，不触发 AT_SECURE。正常应优先方式 A/B。

## 原理

`render_launcher`（本目录已构建，静态 aarch64，1896B，无 libc）：
1. 从 `_start` 的栈取原始 argv/envp；
2. 追加 `LD_PRELOAD=/rdtrace.so`；
3. `execve("/system/bin/render_service.real", argv, envp)`；
4. 若 .real 不存在再试 `.orig`，失败写 stderr 并 exit(127)。

## 部署步骤（overlay upper 内）

1. 把供体原二进制复制成**新文件名**（overlay upper 里新增文件，不冲突 lower）：
   ```
   /mnt/ovl/upper/system/bin/render_service.real   ← 内容 = 原 /system/bin/render_service
   ```
   （preinit 用 copy_file 从 `/mnt/sysro/system/bin/render_service` 复制；
   或 host 侧预置。注意保持可执行权限 0755。）
2. 把 `render_launcher` 放到 overlay upper 的同名路径，**覆盖** lower 的 render_service：
   ```
   /mnt/ovl/upper/system/bin/render_service        ← 内容 = render_launcher
   ```
   overlayfs 语义：upper 有同名文件时 merged 视图优先 upper，无需删除 lower。
3. 启动后 render_service 进程实际先跑 launcher，再 exec `.real`，探针随之加载。

## SELinux 风险（重要）

H7 init 在 fork 后对 render_service 设置 `secon = u:r:render_service:s0`；
overlay upper(tmpfs) 里的 launcher 文件标签（tmpfs 默认）可能不被该域允许 `execute`，
表现为 exec 返回 `EACCES/EPERM`（日志/`dmesg | grep avc`）。

处理方式：
1. 离线读取供体文件标签（`getfattr -d -m - /mnt/sysro/system/bin/render_service`，
   若无 getfattr 可用 `getxattr` 小工具/`debugfs`；EROFS 镜像可能保留 security.selinux）；
2. 在 preinit 中给 overlay 两份文件设置相同标签（raw syscall `lsetxattr` =
   aarch64 `__NR_lsetxattr`=6，或 `setxattr`=5）：
   ```c
   /* 示例：label 以实际策略为准，常见形如 u:object_r:render_service_exec:s0 */
   lsetxattr("/usr/system/bin/render_service", "security.selinux",
             "u:object_r:render_service_exec:s0", len, 0);
   ```
3. 若策略对该域根本不允许执行 overlay/tmpfs 文件 → 放弃 launcher，改用 README §4 的
   ptrace/ftrace 兜底，或把 launcher 放到 `system.img`（需重打包镜像，成本高）。

## 验证

1. 日志出现 `F=L` 且 cmdline 为 `/system/bin/render_service.real` 之类；
2. `ps -o comm,cmdline -p <pid>`（或 snapshot）看到 render_service 进程；
3. 若 launcher 执行失败，stderr 有 `render_launcher: exec .real/.orig failed`，
   会随 h7 日志/控制台可见。

## 兜底方案（静态/无法改文件时）

- **ptrace tracer**：preinit fork tracer，按 comm 找到 render_service 后 `PTRACE_SEIZE` +
  `PTRACE_O_TRACESYSGOOD`，读 `PTRACE_GETREGSET` 的 x8（syscall 号）与 x0~x5 参数，
  记录到 `/cache/h7-bringup/render-ptrace.log`。缺点：轮询发现进程有延迟、单步开销大，
  2~6s 窗口内可能丢失最后调用，但可与探针日志交叉验证。
- **ftrace/kprobe + live reader**：若 DBY 4.19 内核启用 `CONFIG_KPROBE_EVENTS`/
  `CONFIG_FTRACE`，preinit 启动一个持续读 `/sys/kernel/debug/tracing/trace_pipe` 并落盘到
  `/cache` 的进程，再配置 kprobe：
  ```
  echo 'p:ioctl __arm64_sys_ioctl' > kprobe_events
  echo 'comm == "render_service"' > events/kprobes/ioctl/filter
  echo 1 > events/kprobes/ioctl/enable
  ```
  panic 前内核 ring 内容由 reader 实时落盘，不依赖 pstore。
  检查支持：`ls /sys/kernel/debug/tracing/`、`cat /proc/config.gz | zcat | grep KPROBE`。
