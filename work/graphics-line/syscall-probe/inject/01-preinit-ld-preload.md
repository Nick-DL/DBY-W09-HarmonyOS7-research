# 注入方式 A：preinit 环境变量 LD_PRELOAD（首选）

适用：render_service 动态链接（供体 `/system/bin/render_service` 是 PIE + musl，0755 root，
无 file caps）——正常情况选本方式。

## 前置事实（当前 preinit 已具备）

现 preinit（`h7_preinit_v62.c` / `harness-v2/build/*/h7_preinit_*.c`）在 chroot 后 exec H7
第二阶段 init 时已有：
```c
char *envp[4];
envp[0] = "PATH=/system/bin:/vendor/bin:/bin:/sbin";
envp[1] = "HOME=/";
envp[2] = "LD_PRELOAD=/system/lib64/reboot_trap.so:/system/lib64/kick_pid1.so";
envp[3] = 0;
```
H7 init 本身是**静态**二进制（preload 对它无效，属预期）；它 fork/exec 的 render_service
是动态的，会继承这个 env。

## patch 步骤

### 1) ramdisk 放探针

把本目录 `librtrace.so` 打进 recovery-ramdisk 根，命名 `/rdtrace.so`
（打包进 initramfs 即可，和 `/init` 同级）。

### 2) chroot 前复制进新根

ramdisk 根在 `chroot("/usr")` 后不可见，必须在 overlay 挂载到 `/usr` 之后、chroot 之前复制：
```c
/* /usr 就是 chroot 后的 "/"，所以新根中的路径是 /rdtrace.so */
copy_file("/rdtrace.so", "/usr/rdtrace.so");   /* preinit 已有 copy_file() 辅助函数 */
```
若 overlay 还没挂好，可先复制到 `/mnt/ovl/upper/rdtrace.so`（overlay upper 里的新文件在
`/usr/rdtrace.so` 可见）。

### 3) envp 追加

```c
char *envp[7];
envp[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin:/sbin";
envp[1] = (char *)"HOME=/";
envp[2] = (char *)"LD_PRELOAD=/system/lib64/reboot_trap.so:/system/lib64/kick_pid1.so:/rdtrace.so";
envp[3] = (char *)"RTRACE_TARGET=render_service";
envp[4] = (char *)"RTRACE_FSYNC_MS=200";     /* 更紧的落盘间隔，硬复位少丢行 */
envp[5] = (char *)"RTRACE_LOG=/cache/h7-bringup/render-syscall.log";  /* 可省略，默认就是这个 */
envp[6] = 0;
```

### 4) 日志目录

`/cache` 已由 preinit bind 到 `/mnt/cache`（现有逻辑），只需保证宿主侧目录存在：
```c
sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup", 0755);
```

## 验证

- 启动后（复位前）从 recovery 侧 `adb shell ls -l /cache/h7-bringup/render-syscall.log`
  应能看到文件在增长；
- 复位后 pull 日志，`grep 'F=L'` 应出现类似：
  ```
  t=... C=render_service F=L comm=render_service cmd=/system/bin/render_service enabled=1 ...
  ```
  出现该行 = 注入成功；若没有，按 README §4 判断 AT_SECURE/静态并改方式 B/C。

## 注意事项

- `LD_PRELOAD` 里顺序无关；探针自身 target 过滤（默认 render_service）保证其它服务只承担
  一次 constructor 检查。
- 不要把它加到 init_early 的进程（静态，无效）。
- 与已有 `reboot_trap.so`/`kick_pid1.so` 共存无冲突（它们路径在 /system/lib64，探针在 /）。
