# 方案 B（kprobe）为何在 DBY 上不可用，以及未来写法

## 结论：不可用（不是配置没开，是内核没有编译 kprobe）

证据（`evidence/00-recon.txt`）：

1. 运行设备 `/proc/config.gz` 快照（`outputs/baseline-20261107/kernel.config`）里：
   - `CONFIG_HAVE_KPROBES=y`（架构支持）
   - 但**没有** `CONFIG_KPROBES=y`、没有 `CONFIG_KPROBE_EVENTS=y`
   - 对比：`CONFIG_UPROBES=y`、`CONFIG_UPROBE_EVENTS=y`、`CONFIG_BPF_EVENTS=y` 都是 y
2. 运行内核 `/proc/kallsyms` 快照（`work/current-kallsyms.txt`）中：
   - `register_kprobe` / `unregister_kprobe` / `kprobe_events` 相关符号 **0 个**
   - `uprobe_*` 符号 34 个（`uprobe_event_define_fields` 等，证明 uprobe_events 可用）
3. 因此 `/sys/kernel/debug/tracing/kprobe_events` 不会存在，`echo 'p:... __arm64_sys_ioctl'` 无法工作。

即使换到有 kprobe 的内核，`CONFIG_FTRACE_SYSCALLS=n` 也意味着 syscall 的 `sys_enter_*` 事件不存在，
只能挂 `__arm64_sys_*` 函数入口：

## 若未来内核包含 CONFIG_KPROBES + CONFIG_KPROBE_EVENTS，可这样写（记录备用）

kprobe 挂在 syscall wrapper 函数入口，第一个参数是 `struct pt_regs *`（x0），
pt_regs 的 `regs[0..]` 依次是 syscall 参数（arm64）：

```
p:k_ioctl   __arm64_sys_ioctl   fd=+0(%x0):u64 cmd=+8(%x0):u64 arg=+16(%x0):u64
p:k_openat  __arm64_sys_openat  dfd=+0(%x0):u64 path=+8(%x0):u64 flags=+16(%x0):u64
p:k_mmap    __arm64_sys_mmap    addr=+0(%x0):u64 len=+8(%x0):u64 prot=+16(%x0):u64 flags=+24(%x0):u64 fd=+32(%x0):u64
r:k_egl_init_ret eglInitialize $retval
p:k_panic   panic               fmt=%x0:string
```

- `+0(%x0):u64` 读取 pt_regs 里的寄存器槽（需要内核 4.19 kprobe fetcharg 支持内存解引用）；
- `r:` 返回探针可配合 `$retval`；
- 过滤同样用 `events/kprobes/<name>/filter = common_pid == PID`；
- 若允许，`events/kprobes/k_panic/trigger` 写 `snapshot` 可在 panic 入口冻结一份 trace，
  但 DBY 无 pstore/ramoops，复位后仍拿不到 snapshot（除非有串口或内核 dump 机制）。

## 方案 C（本补丁的兜底，不依赖 uprobe）

如果运行时发现 `uprobe_events` 写入失败（status 文件里 `ft_*` 值为 -1），仍保留：

1. **tracepoint 事件**（CONFIG_EVENT_TRACING=y）：`sched/sched_process_exec`、`sched/sched_process_exit`、
   `signal/signal_generate`（存在则启用，filter common_pid==render pid）——能区分 render 是
   正常 exit、被信号杀、还是内核崩；
2. **`/dev/kmsg` dumper**：复位前最后内核消息（Oops/BUG/SDE 错误/panic 行），已实现；
3. **`ftrace_dump_on_oops=1`**：panic 时把 trace 打到 console（本机 loglevel=0，看不到，但留着无害）；
4. 如果 `/proc/sys/kernel/printk` 可写，可临时抬到 `8 8 8 8`（v88 已有类似动作），
   仍无串口则 console 不可采集，只能依赖 kmsg 文件。

**结论**：在 DBY 4.19 上，**uprobe + tracepoint + kmsg dumper** 是可行组合；kprobe 属于“如果将来重编内核才考虑”的选项。
