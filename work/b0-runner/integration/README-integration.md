# B0 与 preinit / harness-v2 的集成说明（M2）

本目录**不修改** `work/boot-image/` 下任何源码。与现有启动器的集成通过
**注入 hook 到 preinit 的副本**完成（`integration/patch_b0_runner.py`），
与 `work/harness-v2/tools/patch_init_c.py` 的既有做法一致。

M2 镜像基于 `h7_preinit_v72.c` 快照，构建流程额外做两件事：
1. **strip 直连 samgr 探针**（v70+ base 里用于 M1 实验的
   `/* direct samgr probe */` + sampler 两个代码块，共 150 行）——保证一次启动里
   只有 B0 runner 启动 samgr，不会两个 samgr 抢 binder service manager；
2. 注入 B0 hook（fork/exec `/b0runner`），再由 harness-v2 的 `patch_init_c.py`
   注入 probe hook（`/h7probe` + deadman 缩短到 200s）。

## 1. hook 做什么

在 `h7_preinit_vNN.c` 的最终块之前：

```c
/* chroot and exec the H7 second-stage init as PID1 */
```

插入（完整代码见 `b0-spawn-snippet.c` / `preinit-b0-runner.patch`）：

```c
{
    i64 b0_pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (b0_pid == 0) {
        char *b0_av[2]; b0_av[0] = (char *)"/b0runner"; b0_av[1] = 0;
        char *b0_env[3]; b0_env[0] = (char *)"PATH=/"; b0_env[1] = (char *)"HOME=/";
        b0_env[2] = 0;
        sys3(SYS_execve, (i64)b0_av[0], (i64)b0_av, (i64)b0_env);
        sys1(SYS_exit, 0);
    }
    mlog("b0runner pid", b0_pid);
}
```

时序：preinit 已挂好 `/usr`（H7 根）/`/mnt/cache`/`/dev`，尚未 `chroot`/exec H7 init。
hook 在这里 fork 出 `/b0runner` 子进程；随后 PID1 照常 exec `/bin/init --second-stage`。
runner 先等 H7 init 建好 param 服务 socket，再**延迟 15s**（等 /dev/socket 准备），
chroot `/usr`、修 /dev 节点、按表顺序拉起 7 个服务。

为什么放在这里而不是 init.cfg 的 job：
- 不依赖 H7 init 的 cfg 解析（主线卡在 ServiceStart invalid，自定义 service cfg 也不稳）；
- runner 早于 init 存在，可覆盖 init 启动的完整窗口；
- runner 不是 init 服务，init 不会把它计入服务表/杀它；它退出时 OH init 对未知 pid 的
  SIGCHLD 处理是安全的（`init_signal_handler.c` 中 service==NULL 时只打印 "Unknown"）。

## 2. 方法 A：直接用预构建镜像（推荐，最省事）

```powershell
# 工作目录 D:\MatePad11\HarmonyOS7-DBY-W09
powershell -ExecutionPolicy Bypass -File work\flash-session\run_recovery_test.ps1 `
  -Image "D:\MatePad11\HarmonyOS7-DBY-W09\work\b0-runner\build\image-b0-m2\recovery_ramdisk-b0-b0-m2.img" `
  -Tag b0-m2
powershell -ExecutionPolicy Bypass -File work\harness-v2\collect\collect_and_report.ps1 -Tag b0-m2
```

镜像已包含：B0 hook（`/b0runner`）+ harness-v2 探针 hook（`/h7probe` + `probe-plan.txt`，
deadman 200s）+ 现有 LD_PRELOAD stubs；base v72 的 DBY VDI 注入逻辑保留
（若设备上有 `/mnt/data/h7-port-test-store/dby-vdi` 资产会自动 bind 到 vendor lib）。

## 3. 方法 B：用 harness-v2 流水线重建

```bash
# WSL, 项目根
# (1) 只做 B0 patch + strip 直连 samgr 探针（boot-image 源保持只读）
python3 work/b0-runner/integration/patch_b0_runner.py \
  --base work/boot-image/h7/h7_preinit_v72.c \
  --out  work/b0-runner/build/preinit_b0/h7_preinit_v72_b0.c --strip-probe \
  --diff-out work/b0-runner/integration/preinit-b0-runner.patch

# (2) harness-v2 在 B0 patch 之上再注入它自己的 probe hook（anchor 被保留，已验证）
bash work/harness-v2/tools/build_probe_image.sh --tag b0-m2 \
  --plan work/b0-runner/plans/b0-m2-probe-plan.txt \
  --deadman 200 \
  --base work/b0-runner/build/preinit_b0/h7_preinit_v72_b0.c \
  --extra-file work/b0-runner/build/b0runner:/b0runner
```

或一步到位（本目录脚本，产物落在 `work/b0-runner/build/image-<tag>/`）：

```bash
bash work/b0-runner/tools/build_b0_image.sh --tag b0-m2
# 可选：--base <指定preinit> --deadman 200 --runner-args "--only samgr --delay-ms 20000"
```

`build_b0_image.sh` 内部顺序：校验 plan → 快照 base → B0 patch（strip+MERGE）→
harness patch（deadman+probe hook）→ 编译 preinit + h7probe → 组装 initramfs →
newc cpio → 拼接 stock recovery_ramdisk header → manifest。

## 4. 方法 C：手工 patch（不用注入器）

1. 复制 `work/boot-image/h7/h7_preinit_vNN.c` 到构建目录；
2. （M2 建议）删掉 base 里的直连 samgr 探针/采样两个代码块（若存在）；
3. 把 `b0-spawn-snippet.c` 的 hook 块粘到
   `/* chroot and exec the H7 second-stage init as PID1 */` 之前；
4. 按现有 `build_h7_dsNN.sh` 的流程编译 preinit，并把 `build/b0runner` 拷到 initramfs
   根目录（`$TREE/b0runner`，mode 0755）；
5. 打包镜像（stock recovery_ramdisk header 拼接逻辑见 `build_h7_ds70.sh` 或
   `work/harness-v2/tools/build_probe_image.sh`）。

## 5. 调参与开关（/b0-runner.args，空白分隔）

`build_b0_image.sh --runner-args "<args>"` 会写入 initramfs 的 `/b0-runner.args`，
由 runner 启动时读取。常用：
- `--delay-ms 20000`：延长启动延迟（默认 15000）；
- `--step-delay-ms 3000`：服务之间拉长间隔（默认 2000）；
- `--only samgr,hdf_devmgr` / `--skip render_service,foundation`：单服务排查；
- `--all`：包含 ueventd（默认关闭）；
- `--duration 150`：跑 150s 后退出（默认无限期常驻）；
- `--wait 90`：等 H7 init param 服务的最长秒数（默认 60）。
全关：删掉 `/b0runner` 或把 hook 去掉即回到原行为（exec 失败只影响 runner，不影响 PID1
继续 exec H7 init）。

## 6. 回滚

- 测试结束按项目既定流程恢复原厂 recovery/recovery_ramdisk 并核对基线哈希
  （Lead 的 `restore_recovery.ps1` / flash-session 流程）。
- 本目录未修改 boot-image，回滚不需要还原任何源码；`build/` 可随时删除重建。

## 7. 已做的离线集成验证（`tools/verify_integration.sh`，全 PASS）

1. `patch_b0_runner.py` 在 v72 快照上成功 strip（150 行探针块）+ 注入（diff 见
   `preinit-b0-runner.patch`，仅新增 hook 块）；
2. `harness-v2 patch_init_c.py` 以 B0-patched 文件为 base 再次注入成功（双 hook 共存，
   B0 hook 恰好 1 个、HARNESS hook 恰好 1 个），双 hook 源编译通过；
3. 编译出的 `/init` 同时包含字符串 `/b0runner`、`b0runner pid`、`/h7probe`、`/probe-plan.txt`；
4. 镜像 cpio 中 `/b0runner` 的 payload sha256 == `build/b0runner`；
5. probe plan 通过 harness-v2 的 plan 校验器（30 steps / max 140s < deadman 200s）。
