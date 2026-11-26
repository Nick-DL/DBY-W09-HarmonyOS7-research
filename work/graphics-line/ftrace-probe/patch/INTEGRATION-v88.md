# 集成说明：把 ftrace_probe_section.h 接进 h7_preinit_v88.c

目标：在 v88 基础上新增 **1 个 include + 3 处调用**（不动原逻辑），生成 v89。
行号以 `work/boot-image/h7/h7_preinit_v88.c` 为准（v88 共 ~2140 行）。

## 1. 放置头文件 + include

1) 把 `patch/ftrace_probe_section.h` 复制到 `work/boot-image/h7/ftrace_probe_section.h`。
2) 在 v88 的 helper 定义之后（`mlog()` 定义结束、`dump_pstore` / 业务函数之前；约 **v88 line 145** 附近，
   即 `static void mlog(const char *tag, i64 val) { ... }` 之后）加入：

```c
/* task-24: kernel-side ftrace/uprobe forensic tracer (see graphics-line/ftrace-probe) */
#include "ftrace_probe_section.h"
```

> 该 header 自带 raw syscall / 字符串 / 状态输出实现，不依赖 v88 的 helper，`ft_*` 前缀避免符号冲突。

## 2. 初始化（挂载 + 注册 uprobe + 启动 dumper）

插入位置：**所有 H7 镜像挂载完成之后、render launcher 之前**，即 v88 的
`/* single render_service launcher (auditor syscall probe + kmsg markers) */` 注释块（约 **line 1816**）之前。
推荐插在该注释块正上方：

```c
    /* task-24: mount tracefs, register libc/EGL uprobes, start fsync dumpers */
    ftrace_probe_init();
    ftrace_probe_mark("PREINIT-FTRACE-READY");
```

注意：**必须**放在 `/usr`、`/usr/vendor` 等挂载之后（uprobe 注册路径是 `/usr/system/...`、`/usr/vendor/...`；
v88 中 `/usr` 在 ~1415 行挂载、`/usr/vendor` 在 ~1433 行挂载；`/mnt/cache` 在 ~1218 行已挂载）。

## 3. 绑定 render 子进程 PID（filter + tracing_on）

v88 的 render launcher 块（约 line 1816–1861）：

```c
    /* single render_service launcher (auditor syscall probe + kmsg markers) */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) { ... child sleeps 20 s, chroots, execs render_service ... }
        mlog("render probe pid", pid);
    }
```

在 `mlog("render probe pid", pid);` **之后**加一行：

```c
        ftrace_probe_attach(pid);          /* common_pid 过滤器 + 开 tracing_on */
```

子进程在 exec 前会 **睡眠 20 s**（v88 现有逻辑），所以父进程的 attach 有充足时间完成，
不存在“子进程已 exec 但 filter 还没写”的竞态。

## 4. 子进程 exec 前打标记（可选但推荐）

在 child 内、现有 kmsg 标记 `R87-EXEC-RENDER` 写入之后、`sys3(SYS_execve, ...)` 之前加：

```c
                    ftrace_probe_mark("RENDER-EXEC");
```

（child 由 clone 继承父进程已打开的 trace_marker fd，可在 chroot 后继续使用；不需要路径。）

## 5. H7 init exec 前标记（可选）

在 v88 最后 `sys3(SYS_execve, (i64)"/bin/init", ...)` 之前（约 line 2132）加：

```c
        ftrace_probe_mark("H7-INIT-EXEC");
```

## 6. 编译/构建

v88 原构建流程不变（`work/harness-v2/tools/build_probe_image.sh --base <v89> ...`）。
头文件与 v88 同一编译单元，无额外链接项；已在主机用
`clang --target=aarch64-linux-gnu -nostdlib -ffreestanding ... -c + ld -static -e _start`
验证可编译可链接（`evidence/02-compile-smoke.txt`）。

## 7. 运行后先看什么

1) `/cache/h7-bringup/ftrace-probe-status.txt`：
   `mount_tracefs=0`（0=成功）、`init_done=1`、`buffer_clock_clear=1`、
   每个 `ft_ioctl/ft_openat/...=`（>0 表示注册成功，-1 表示失败）、`trace_dumper_pid>0`、`kmsg_dumper_pid>0`、
   `attach_pid=<render pid>`、`tracing_on=1`。
2) `/cache/h7-bringup/ftrace-last.txt`（及 `ftrace-last.txt.1`）：本文件与 analysis/parse_ftrace.py 配合看。
3) `/cache/h7-bringup/kmsg-tail.txt`：复位前最后内核消息。

若 `mount_tracefs` 非 0：v88 的 `/sys` 可能未挂 sysfs；可在 v88 现有 `mount_retry("sysfs","/usr/sys",...)`
之前手动 `mount("sysfs","/sys","sysfs")`（一般 initramfs 已由内核挂好，正常应成功）。
