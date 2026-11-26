# work/b0-runner — B0 伴跑 runner（M2：多服务扩展 + /dev 修复）

- 任务：shared task-16（P2 主推：samgr→hdf→foundation→render 多服务扩展 + /dev 修复）。
  作者：mini-init-architect。前序：task-14（B0 骨架 / b0-m1 镜像）。
- 状态：**离线实现 + 离线验证完成**；未碰实机、未刷写任何分区、未修改 `work/boot-image/` 源码。
- 背景：M1 已由 Lead 用 v70 直连 exec 验证（samgr 常驻 60s+、binder_fds=2）；
  b0-m1 的 runner 链路（fork/uid/gid/chroot）已通，但 samgr 启动过早（缺 /dev/kmsg，exit 255）。
- base：`work/boot-image/h7/h7_preinit_v72.c` 的构建时快照
  （sha256 `7e16ed8ce3dcc31aeb21edb3af633884070e6e1da966bbc96a55b5c37e2cbbf0`；
  构建脚本自动取最新版本并先做快照，避免与 Lead 并发编辑竞态）。

## 一句话结论

M2 把 B0 runner 扩展为**延迟 15s 启动 + /dev 节点修复 + 7 个服务按依赖顺序拉起（失败继续）**：
`samgr → hdf_devmgr → composer_host → allocator_host → render_service → foundation → appspawn`。
一个 200s deadman 的 recovery 镜像（`build/image-b0-m2/recovery_ramdisk-b0-b0-m2.img`）
在一次刷机里同时回答：samgr 回归是否保持、HDF/显示 composer 在 DBY 上能走多远、
foundation/appspawn 卡在哪里。**服务失败不会再中断 runner**，失败原因由各服务日志与
`b0-runner.log`/`b0-status.txt` 记录。

## 产物与指纹（可复现）

| 产物 | 路径 | SHA256 |
|---|---|---|
| 待刷镜像（recovery_ramdisk，37,748,736 B） | `build/image-b0-m2/recovery_ramdisk-b0-b0-m2.img` | `c75228492b6109b9a21686075424445f1df244f8eaad0d70e6ffd2f730ebe457` |
| runner 二进制（aarch64 静态 freestanding，55,616 B） | `build/b0runner` | `ec59cdd78ba4c0b65805afd2209be43042ba43cb8f168f3f4c5330c01ff8f0d4` |
| base preinit（构建时快照） | `build/image-b0-m2/base_preinit_snapshot.c`（源：`h7_preinit_v72.c`） | `7e16ed8ce3dcc31aeb21edb3af633884070e6e1da966bbc96a55b5c37e2cbbf0` |
| B0 patched（含 strip 掉 v72 直连 samgr 探针块） | `build/image-b0-m2/h7_preinit_b0-m2_b0.c` | `527f93647a22bbb2c286a4c92996d00a334e166a555de478b8aeaaba3d8fdc99` |
| 最终 patched（B0 + h7probe 双 hook，deadman=200） | `build/image-b0-m2/h7_preinit_b0-m2.c` | `22406c39db29a5787f59b6d83a09fc0a4211fb4ad99470eb27191888c14fdab8` |
| 探针 plan | `plans/b0-m2-probe-plan.txt` | `440ca6feef6e54b1eeb3f536a1fefe498168102429ed40d0fb344b173270dfec` |
| 完整 manifest | `build/image-b0-m2/manifest.json` | — |

> 构建会自动移除 base 里 v70+ 的"M1 直连 samgr 探针/采样"两个临时代码块
> （`direct samgr probe` + sampler，共 150 行），确保一次启动里**只有一个 samgr 启动者**
> （B0 runner），避免两个 samgr 抢 binder service manager。其余 base 内容保持原样。

## Lead 现在就能做的两步（实机由 Lead 执行，本目录不碰设备）

```powershell
# 工作目录 D:\MatePad11\HarmonyOS7-DBY-W09
# 1) 刷 recovery_ramdisk（零风险通道；boot/ramdisk/dtbo/super/userdata 都不动）
powershell -ExecutionPolicy Bypass -File work\flash-session\run_recovery_test.ps1 `
  -Image "D:\MatePad11\HarmonyOS7-DBY-W09\work\b0-runner\build\image-b0-m2\recovery_ramdisk-b0-b0-m2.img" `
  -Tag b0-m2

# 2) 拉取证据 + 结构化报告（harness-v2）
powershell -ExecutionPolicy Bypass -File work\harness-v2\collect\collect_and_report.ps1 -Tag b0-m2
```

时间线：runner 延迟 15s（等 H7 init 完成 /dev/socket 准备）→ 修 /dev → 16s 起 samgr →
每 2s 起下一个服务 → 最后 appspawn ~28s；探针在 18–140s 抓 30 个点；200s deadman 回 Android。
预计整轮 ≈ 4.5 分钟。

**M2 通过判据（一次刷机回答）**
1. `b0-runner.log`：`delay_ms=15000`、`delay done`、`devfix summary created=...`、
   7 条 `start name=...`（或明确 `skip missing`/`socket-bind` 失败）；
2. samgr 回归：`sample name=samgr ... alive=1 binder>=1`；
3. hdf_devmgr：`sample ... alive=1` **或** 其日志给出 DBY 上的明确失败原因（HDF 驱动缺口）；
4. foundation 有进展：`b0-foundation.log` 非空（BMS/AMS/WMS 初始化日志）或明确 blocker；
5. appspawn：`/dev/unix/socket/AppSpawn` 已创建 + 进程状态可判定；
6. `b0-status.txt` 有 7 个服务的最终 alive/binder/code。

**判定标准**：samgr 回归保持 + 其余服务"要么常驻、要么有明确可解释的失败"即 M2 达成；
若某服务因缺库/缺目录/权限这类 runner 可补的问题失败，则进入 M3（小步扩展）。

## 服务清单与启动顺序（默认全开，--only/--skip 可调）

| # | 服务 | path/argv | uid | gids | caps | 预建目录 | socket | bootevent |
|---|---|---|---|---|---|---|---|---|
| 1 | samgr | `/system/bin/samgr` | 5555 | 5555,1000,3009,1065 | – | 1 | – | bootevent.samgr.ready |
| 2 | hdf_devmgr | `/system/bin/hdf_devmgr` | 3044 | 3044,3009,3066,1065 | – | 0 | – | bootevent.hdf_devmgr.ready |
| 3 | composer_host | `/vendor/bin/hdf_devhost -i 12 -n composer_host -p -8 -s 2` | 3036 | 3036,1003,3070,3071,3072,5004 | SYS_NICE,DAC_OVERRIDE,DAC_READ_SEARCH | 0 | – | – |
| 4 | allocator_host | `/vendor/bin/hdf_devhost -i 11 -n allocator_host` | 3041 | 3041,1003,3070 | DAC_OVERRIDE,DAC_READ_SEARCH | 0 | – | – |
| 5 | render_service | `/system/bin/render_service` | 1003 | 1000,5000,1065,3070,3036 | SYS_NICE | 19 | – | bootevent.renderservice.ready |
| 6 | foundation | `/system/bin/sa_main /system/profile/foundation.json` | 5523 | 1000,6005,6666,1065,2002,7011 | SYS_PTRACE,KILL | 21 | – | bootevent.bms.main.bundles.ready |
| 7 | appspawn | `/system/bin/appspawn -mode appspawn ...`（argv 逐元素照抄 cfg） | 0 | 0 | – | 8 | AppSpawn（0660 root:6005） | bootevent.appspawn.started |

- `ueventd` 仍在表里但默认不启动（`run_by_default=0`；`--all` 可尝试，需要 netlink socket env，骨架未实现）。
- 预建目录来自供体 cfg 的 job `mkdir` 命令行（含 mode/uid/gid），由生成器自动提取
  （render_service 19 个、foundation 21 个、appspawn 8 个、samgr 1 个）。
- caps 通过 `prctl(PR_SET_KEEPCAPS)` + `capset` 在 setuid 后重新授予非 root 服务；
  root 服务（appspawn）不处理。
- socket 在父进程（root）fork 前创建：bind + chmod + chown + listen，
  子进程通过 `OHOS_SOCKET_AppSpawn=<fd>` 环境变量获得（与 H7 init 语义一致）。

## runner 行为（M2 新增，相对 M1）

1. **`--delay-ms`（默认 15000）**：等 H7 init 完成 /dev 与 socket 准备后再继续；
   b0-m1 的 samgr exit 255 就是启动过早（缺 /dev/kmsg）导致的。
2. **chroot 后 /dev 修复**：缺啥补啥（kmsg/null/zero/random/urandom/console/tty/ptmx/full，
   含 major/minor/mode），并把 `/dev/binder`、`/dev/hwbinder`、`/dev/vndbinder`
   尝试 symlink 回 `/dev/binderfs/<name>`；日志 `devfix created=` / `devfix summary ...`。
3. **多服务顺序启动**：按表 order 逐个 fork；每项之间 `--step-delay-ms`（默认 2000）；
   单个服务失败（exec 失败/路径缺失）**继续下一个**；启动完成后统一进入观测循环。
4. **每服务准备**：预建目录、可选 socket、统一 env（PATH/LD_LIBRARY_PATH/HOME）、
   `setsid()`、stdout/stderr→`<logdir>/b0-<name>.log`、chdir("/")、setgroups/setgid/setuid、caps。
5. **状态采样**：每 2s 存活检查；t=3/10/30/60s 采样 `/proc/<pid>/status`（Uid/Gid 行）、
   `/proc/<pid>/fd`（统计 binder fd 并逐条记录）、**直接子进程数 children**；每 5s 刷新
   `b0-status.txt`；子进程退出记录 `exit name=... code=... signal=...`。
6. **默认无限期常驻**（`--duration N` 可退出）：设备上随 deadman 复位一起结束，
   避免 PID1 收到 runner 的 SIGCHLD；bounded 模式（host 自测）在全部服务退出后提前结束。
7. 完整参数：`--delay-ms N`、`--step-delay-ms N`、`--only a,b`、`--skip a,b`、`--all`、
   `--list-plan`（离线打印选择结果）、`--devfix-only`、`--devfix-prefix DIR`（host 自测用）、
   `--duration N`、`--wait N`、`--logdir DIR`、`--no-chroot`、`--no-kmsg`，
   以及单服务模式 `<program> [uid] [log]`。
   集成侧可在 initramfs 放 `/b0-runner.args` 覆盖（空白分隔）。

## 集成方式（三种，任选）

1. **直接用本目录预构建镜像**（最快）：见上文两步。
2. **用 harness-v2 流水线重建**：
   ```bash
   python3 work/b0-runner/integration/patch_b0_runner.py \
     --base work/boot-image/h7/h7_preinit_v72.c \
     --out  work/b0-runner/build/preinit_b0/h7_preinit_v72_b0.c --strip-probe
   bash work/harness-v2/tools/build_probe_image.sh --tag b0-m2 \
     --plan work/b0-runner/plans/b0-m2-probe-plan.txt --deadman 200 \
     --base work/b0-runner/build/preinit_b0/h7_preinit_v72_b0.c \
     --extra-file work/b0-runner/build/b0runner:/b0runner
   ```
3. **手工 patch**：见 `integration/README-integration.md`。

> 若 Lead 之后生成更新的 `h7_preinit_vNN.c`：重跑
> `bash work/b0-runner/tools/build_b0_image.sh --tag <new>` 自动 rebase
> （会重新做快照、strip 直连 samgr 探针、注入 B0/h7probe hook，manifest 记录全部哈希）。

### 与 base v72 的 DBY VDI 注入协同（无需额外工作）

base v72 自带 task-13 的"DBY VDI 注入"代码：启动时会创建 `/dev/dri/card0`、放宽
`/dev/kgsl-3d0` 权限；若设备上存在 `/mnt/data/h7-port-test-store/dby-vdi/` 目录且包含
`libdisplay_composer_vdi_impl.z.so` / `libdisplay_buffer_vdi_impl.z.so`（以及可选的
`dby_vdi_selftest` + `SELFTEST_ON` 标记），它会在 exec H7 init 前把 DBY 版 VDI
bind-mount 覆盖到 `/usr/vendor/lib64/...`。
本镜像原样保留该逻辑（只删了直连 samgr 探针），因此：
- 不放 dby-vdi 资产时：composer/render 预期失败（Kirin VDI），日志会说明；
- 放入 dby-vdi 资产后：composer_host/render_service 会加载 DBY 版 VDI（task-13 的产物），
  这正是 M2 之后验证"首次 UI"的推荐路径。镜像无需重建。

## 离线验证结果（全部通过，可复跑）

| # | 校验 | 命令 | 结果 |
|---|---|---|---|
| 1 | runner 编译 + ELF/字符串离线检查 | `bash tools/build_b0_runner.sh --check` | PASS（55,616 B，aarch64 static，7 个服务路径/dev 路径/环境变量字符串齐全） |
| 2 | host 逻辑自测（delay/list-plan/devfix/fork/uid/env/采样/退出码） | `bash tools/selftest_host.sh` | **58/58 PASS** |
| 3 | 服务表一致性（8 服务逐项：argv/uid/gids/caps/socket/bootevent/rbd） | `python3 scripts/check_service_table.py` | PASS（fails=0） |
| 4 | 镜像离线校验（header/cpio/权限/嵌入哈希/双 hook/plan+deadman） | `python3 tools/verify_b0_image.py` | PASS（fails=0） |
| 5 | 集成校验（表 + harness plan 校验器 + hook 链编译 + 镜像） | `bash tools/verify_integration.sh` | PASS（fails=0） |

证据文件：`verification/{service-table-check,selftest-output,image-check,integration-check}.txt` + `verification/SUMMARY.md`。

host 自测覆盖的 M2 新特性（同一份 C 代码，libc shim）：
- `--delay-ms 1200` 实际延迟 ≥1.1s；
- `--list-plan`：默认 7 服务 enabled、ueventd disabled、顺序/uid/gids/caps/socket/预建目录字段正确；
- `--only samgr` / `--skip foundation,render_service` 过滤正确；
- `--devfix-prefix` 假根：/dev/binder→binderfs/binder symlink 创建、/dev/unix/socket 创建、summary 记录。

## 已知限制与风险（诚实声明）

1. **预期失败不是 bug**：composer_host/allocator_host 是 Kirin 显示/分配 VDI（`libdisplay_composer_vdi_impl`），
   DBY 是 msm_drm + Adreno；render_service 还依赖 `/dev/mali0`。M2 的目标是拿到"它们失败在哪一行"
   的证据，失败本身在预期内（图形栈工作流 task-13 的输入）。
2. **hdf_devmgr** 可能加载不上 Kirin 的 HDF 驱动；能起进程/读到 hdfconfig 就算 M2 有效信息；
   真正的 DBY HDF 驱动是后续工作。
3. **foundation** 的 21 个 /data 目录已预建，但仍可能因 bundle 扫描、access token、
   缺少其它 SA 进程等失败；`b0-foundation.log` 是主要判定依据。
4. **appspawn** 的 sandbox 命名空间/cgroup（/dev/pids）未挂载，可能影响其 spawn 能力；
   M2 只看进程与 AppSpawn socket。
5. **param 依赖**：runner 只等 H7 init 的 param 服务，不实现 param；若 H7 init 在当前 base 上
   不启动 param 服务，runner 会 timeout 后继续（日志可见），服务可能退化。
6. **ueventd** 默认不启动（需要 AF_NETLINK socket env 语义，未实现）；设备节点由 runner 的
   devfix 兜底 + H7 init/preinit 已有节点。
7. **base 会漂移**：镜像基于 v72 快照；Lead 更新 preinit 后需重跑 `build_b0_image.sh` 重新生成镜像。
8. **安全边界**：镜像只替换 recovery_ramdisk；runner 不 mount、不写块设备、不 reboot
   （aarch64 二进制内无相关 syscall 调用；离线检查会验证）。

## 下一步（M3 方向）

1. 用一次 b0-m2 实机结果把 7 个服务分成三类：alive / 明确 blocker / runner 可补（缺目录/缺库/权限）；
2. 对"runner 可补"的项做小步扩展（例如补 socket、挂 /dev/pids、补更多 /data 目录、加 LD_PRELOAD stub）；
3. 图形线（composer/allocator/render）交给 task-13 的 DBY DRM/VDI 原型评估，先单独验证
   `dby_vdi_selftest` 四色条，再接 H7 render；
4. 视结果决定是否把 foundation 依赖的支撑服务（param_watcher/storage_manager/access_token 等）
   加入表——表结构已支持，只需 `gen_service_table.py` 的 SERVICES 增加条目并重建。
