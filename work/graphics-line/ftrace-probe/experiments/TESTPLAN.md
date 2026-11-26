# R1 测试计划（v89 + ftrace/uprobe 补丁）

前提：Lead 已按 `patch/INTEGRATION-v88.md` 把补丁接进 v89 → 构建 ds97 镜像（recovery_ramdisk 通道，
boot/ramdisk/dtbo 不动，回滚流程与既有轮次一致）。用户已追加 30 次预算，本计划预计消耗 **1–2 次**。

## Test 1（首选，一次）

构建/刷入/运行：与 ds95/ds96 完全相同的 `run_recovery_test.ps1` 流程，仅镜像换成 v89/ds97。
render 子进程仍按老逻辑 20s 后 exec；复位预期仍会发生（本补丁不修问题，只取证）。

采集（设备回 Android 后）：
```powershell
$adb='D:\Program Files\platform-tools\adb.exe'; $s='DEVICE_SERIAL_REDACTED'
& $adb -s $s shell "su --no-pty -c 'ls -l /cache/h7-bringup/ | grep -E \"ftrace|kmsg|status\"'"
$dst='D:\MatePad11\HarmonyOS7-DBY-W09\work\graphics-line\ftrace-probe\collected\ds97'
New-Item -ItemType Directory -Force -Path $dst | Out-Null
foreach($f in 'ftrace-last.txt','ftrace-last.txt.1','kmsg-tail.txt','kmsg-tail.txt.1',
              'ftrace-probe-status.txt','preinit-status.txt','h7-ds.log'){
  & $adb -s $s pull "/cache/h7-bringup/$f" "$dst\$f" 2>$null
}
```
分析：
```bash
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/graphics-line/ftrace-probe
python3 analysis/parse_ftrace.py collected/ds97 --out collected/ds97 --last-n 300
```

### 判定树（Test 1 结果 → 结论）

| 观察 | 含义 | 下一步 |
|---|---|---|
| `ftrace-probe-status.txt`: `mount_tracefs=0`, `init_done=1`, 各 `ft_*`>0, dumper pid>0 | 取证链路建立成功 | 看 `ftrace-last.txt` |
| 某 `ft_*=-1` | 该 uprobe 注册失败（路径/offset/权限） | 看 `cat /sys/kernel/debug/tracing/uprobe_events`；Test2 用剩余事件或只用 tracepoint+kmsg |
| `ftrace-last.txt` 有 render pid 的 ft_* 事件 | **成功拿到 syscall 序列** | 看“最后 N 条”：最后一个 ioctl 号落在哪个驱动（task-20 C1–C8），以及是否出现 EGL/Maleoon 事件 |
| 有 EGL/Maleoon 事件但很快复位 | 崩溃点在 EGL 初始化/GPU 路径 | 对照 C1（hvgr）/C4（Mesa/libdrm） |
| 最后一个事件是 `ft_ioctl` + DRM magic 0x64 | 崩溃点在我们 DBY VDI/msm_drm 路径 | 对照 C3；检查该 ioctl 参数 |
| 最后一个事件是 fb（0x46xx/FBIO） | Kirin VDI 与 DBY fb0 混用 | 对照 C2 |
| 最后一个事件是 binder 0x62 | IPC 路径 | 对照 C5 |
| 有 `sched_process_exit`/`signal_generate` | render 是被杀/主动退出，非内核 panic | 结合 kmsg；可能 C8（复位分类需修正） |
| `kmsg-tail.txt` 有 Oops/BUG/SDE/underrun | 确认内核崩 | 用最后一行的函数/驱动名定位；与 ftrace 最后事件时间对齐 |
| `ftrace-last.txt` 只有 trace_marker/空 | render 在第一个 libc 函数前就被中断（极早） | 说明 exec 后极早期复位；Test2 增加 `sched_process_exec`/`execve` 观测与更早 attach |

### Test 1 预期产出（回答 Lead 的问题）

1. render 复位前**最后一条 syscall/ioctl 是什么**（设备/驱动类别、请求号、参数寄存器）；
2. 复位属于 **内核 panic（有 kmsg Oops/BUG 证据）** 还是 **用户态信号/退出**；
3. render 是否走到了 `eglInitialize/eglCreateContext`（Maleoon vendor impl vs Mesa fallback 的分叉点），
   以及是否有 `openat("/dev/...")` 相关时序（路径指针 + 后续 ioctl 可以交叉推断）；
4. 初步落到 task-20 的 C1–C8 哪一条，为 G2/G3 的修复方案定方向。

## Test 2（仅在 Test1 信息不足时）

三种增强，按 Test1 观察结果选一种（一次测试只做一种，保持单变量）：

- **T2a（uprobe 未生效）**：Test1 status 显示某 up_* 注册失败/无事件：
  1) 用 `-:uprobes/<name>` + 重新注册，只保留 `ft_ioctl/ft_syscall` 两个；
  2) 把 `libEGL`/`libmaleoon` uprobe 换成 **`librender_service_base.z.so:...` 入口** 或去掉，减少变量；
  3) 目标路径改用 `/usr/system/lib64/libEGL.so`/真实路径复核（status 记录返回值）。
- **T2b（事件太少/太早复位）**：加 `r:` 返回探针、加 `sched_process_exec`、把 `trace_options` 的
  `irq-info`/`sym-addr` 精简、增大 `buffer_size_kb` 到 16384，并把 dumper 改成每条事件后 fsync（缩小丢窗）。
- **T2c（确认 C2 假设）**：用空 stub 覆盖 `libmaleoon_v300.so`（强制 Mesa，参考 task-18 Test1）后再跑 v89，
  对比两次的 `ftrace-last.txt` 最后事件：若第二次不再出现 Maleoon/EGL vendor 事件且复位仍发生 →
  崩溃点在 Mesa/DBY VDI 侧（C3/C4）；若复位消失 → Maleoon/hvgr 路径（C1）。

## 预算与回滚

- 每次测试只写 recovery_ramdisk；测试结束按既有流程恢复原厂 recovery_ramdisk 并核对基线哈希。
- 本补丁不改变复位行为，也不依赖测试成功；即使立即复位，dumper 文件也会保留（fsync 到 /cache）。
- 若日志文件不存在：先确认 `ftrace-probe-status.txt` 是否生成（说明 preinit 走到了 init 调用）；
  若无 status 文件 → 检查 include/调用位置（必须在 cache 挂载之后）。
