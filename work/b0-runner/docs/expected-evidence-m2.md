# B0/M2 实机验证计划与预期证据（多服务：samgr → hdf → composer/render → foundation → appspawn）

> 适用镜像：`work/b0-runner/build/image-b0-m2/recovery_ramdisk-b0-b0-m2.img`
> （sha256 `c75228492b6109b9a21686075424445f1df244f8eaad0d70e6ffd2f730ebe457`，deadman 200s）
> 前置：M1 已用 v70 直连 exec 验证 samgr 可常驻；b0-m1 已验证 runner 的 fork/uid/gid/chroot。
> 本次目标：**一次刷机回答 7 个服务里"谁常驻、谁卡在哪、哪些是 runner 可补的"**。

## 0. 前置条件与边界

- 设备已恢复原厂、运行 HarmonyOS 4.3；adb 可用。
- 只刷 `recovery_ramdisk`（零风险通道）；不碰 boot/ramdisk/dtbo/super/userdata。
- 本镜像与主线实验镜像互斥（同一次启动只能刷一个 recovery_ramdisk）。
- 镜像已移除 base 自带的"M1 直连 samgr 探针"，避免两个 samgr 同时抢 binder service manager。

## 1. 执行（Lead）

```powershell
cd D:\MatePad11\HarmonyOS7-DBY-W09
powershell -ExecutionPolicy Bypass -File work\flash-session\run_recovery_test.ps1 `
  -Image "D:\MatePad11\HarmonyOS7-DBY-W09\work\b0-runner\build\image-b0-m2\recovery_ramdisk-b0-b0-m2.img" `
  -Tag b0-m2
powershell -ExecutionPolicy Bypass -File work\harness-v2\collect\collect_and_report.ps1 -Tag b0-m2
```

boot 内时间线：
```
0–2s    preinit 挂载（H7 root/overlay/vendor/chip_prod/proc/sys/dev/binderfs/cache...）
~2s     B0 runner 启动（pre-chroot root），开始 15s 启动延迟
~15–16s delay done → 等 paramservice（通常已在）→ chroot /usr → /dev 修复
~16s    samgr 启动（+2s）
~18s    hdf_devmgr 启动（+2s）
~20s    composer_host 启动（+2s）
~22s    allocator_host 启动（+2s）
~24s    render_service 启动（+2s）
~26s    foundation 启动（+2s）
~28s    appspawn 启动（socket AppSpawn 预创建）
18–140s h7probe 按 plan 抓 30 个时间点证据
200s    deadman 回 Android（runner 随复位结束）
```

## 2. 证据清单（harness-v2 拉取后检查）

目录：`work/harness-v2/runs/b0-m2/raw/cache-h7-bringup/`

| # | 文件 | 应该看到 | 说明 |
|---|---|---|---|
| E1 | `b0-runner.log` | 头部 `version=2.0.0-m2 ... delay_ms=15000 step_ms=2000`；`delay_ms=15000` + `delay done`；`devfix summary created=N existing=M failed=F`；`socket-created /dev/unix/socket/AppSpawn`；7 条 `start name=... uid=... gids=... caps=... premkdir=... socket=...`；`sample name=... alive=1 binder=N children=M`；`exit name=...`（若有） | runner 主证据 |
| E2 | `b0-samgr.log` | M1 回归：`SAMGR: ... enter init` / `set samgr ready`（非空、不是立刻退出） | 回归 |
| E3 | `b0-hdf_devmgr.log` | 进程启动/HDF 配置加载/驱动缺失的明确报错 | DBY HDF 差距证据 |
| E4 | `b0-composer_host.log` / `b0-allocator_host.log` | VDI 加载失败/显示驱动缺失的明确报错（Kirin VDI 在 DBY 预期失败） | 图形栈输入 |
| E5 | `b0-render_service.log` | RenderService 初始化日志，或 `/dev/mali0`/composer 连接失败原因 | 图形栈输入 |
| E6 | `b0-foundation.log` | BMS/AMS/WMS 初始化日志（libbms/libwms 加载、bundle 扫描），或明确 blocker | 桌面链输入 |
| E7 | `b0-appspawn.log` | appspawn 启动日志；`/dev/unix/socket/AppSpawn` 存在 | spawn 链输入 |
| E8 | `b0-status.txt` | 7 行 `svc <name> pid=... alive=0/1 binder=N code=... signal=...` | 最终快照 |
| E9 | `probe-b0m2.log` | 每个 MARK/SNAP/CAT/EXEC_H7；SNAP 中 `comm=samgr/hdf_devmgr/...` | 独立佐证 |
| E10 | kmsg | `[H7MLOG] b0runner pid=`、`[B0RUN] delay_ms/delay done/devfix/start/...`、`[H7PROBE]` | 时间线对齐 |
| E11 | param 回读（plan 内 EXEC_H7） | `bootevent.samgr.ready=true`；hdf/renderservice 的结果（true/false/报错） | param 握手 |

## 3. M2 判定（按服务）

| 服务 | 通过标准 | 失败也算有效信息（预期） |
|---|---|---|
| samgr | 进程 alive ≥ 60s 且 `binder>=1` | 若失败 ⇒ runner 环境/时序回归，优先修 |
| hdf_devmgr | 进程 alive 或日志有明确 HDF 初始化错误 | Kirin 驱动在 DBY 上不匹配 ⇒ 记入 HDF 移植工作 |
| composer_host / allocator_host | 进程尝试启动并记录 VDI/display 错误 | **大概率失败**（Kirin display VDI vs msm_drm）⇒ 图形栈 task-13 输入 |
| render_service | 进程 alive 或日志给出 composer/GPU 依赖错误 | `/dev/mali0` 缺失是预期 ⇒ 改走 DBY DRM/Mesa 方案 |
| foundation | 进程 alive + 日志出现 BMS/AMS/WMS 初始化 | 缺 bundle/权限/SA 依赖 ⇒ M3 补目录/支撑服务 |
| appspawn | 进程 alive + `/dev/unix/socket/AppSpawn` 存在 | sandbox/cgroup 相关报错 ⇒ M3 补 /dev/pids、sandbox 目录 |

**M2 整体通过**：samgr 回归保持 + 其余 6 个服务每一项都有"alive 或明确可解释的失败"，
且 runner 自身无 `devfix fail`/`socket-bind`/`exec-fail` 级别的环境错误。
达到即表示 B0 多服务工作，下一步是按证据分类补 M3（而不是继续盲试）。

## 4. 失败解释矩阵（runner/环境层，先排查这些再归因服务）

| 现象 | 最可能原因 | 下一步 |
|---|---|---|
| 没有 b0-runner.log / 无 `[B0RUN]` | hook 未生效或 /b0runner 缺失 | 看 kmsg 是否有 `[H7MLOG] b0runner pid=`；检查镜像 cpio（verify_b0_image.py 已离线校验） |
| `delay_ms=...` 后无 `delay done` | 15s 内设备复位/卡死 | 看 preinit 日志与 deadman；不是 runner 逻辑问题 |
| `paramservice timeout` | H7 init 没起 param 服务 | 看 H7 init 是否 exec 成功；runner 会继续，但服务可能退化 |
| `devfix fail` 多条 | /dev 只读或 mknod 权限 | 检查 preinit 的 /dev 挂载（tmpfs?）；可能需要 base 调整 |
| `socket-created` 缺失/`socket-bind ret=` | 目录/SELinux/权限 | 检查 `/dev/unix/socket` 是否可写；dp 提示 |
| `start name=...` 之后立刻 `exit ... code=255/127` | 服务自身早退（缺设备/库/权限） | 看对应 `b0-<name>.log` 首 20 行；255 常见于 H7 服务打开 /dev/kmsg/binder 失败 |
| `skip missing=/system/bin/...` | 供体路径在该 base 上不可见 | 检查 /usr overlay 挂载与路径；base 版本变化 |
| 某服务 alive 但 `binder=0` | 未打开 binder（可能不需要/或打不开） | 看该服务日志；foundation/render 需要 binder |
| 全部服务 alive 但 probe 无 SNAP 进程 | h7probe 未运行 | 检查 init 是否含 `/h7probe` hook 字符串（离线已校验） |

## 5. 采后分析建议（Lead/本 agent）

1. 先看 `b0-status.txt` 的 7 行 → 得到 alive/binder/code 总览；
2. 对每个 failed 服务取 `b0-<name>.log` 尾部 30 行，归类为：
   **A 环境（runner 可补）** / **B 硬件差异（图形/HDF）** / **C 依赖未起（M3 加服务）**；
3. 把 A 类修掉后再刷一次（预计 M3 1–2 次测试）；
4. B 类并入图形/HDF 工作流（task-13/kernel-gap），不占用 M2/M3 测试预算；
5. 若 samgr 也回归失败，优先排查 delay/devfix 与 base 差异（与 M1 的 v70 直连路径对比）。

## 6. 通过后的下一步（M3 候选）

- foundation 依赖：`param_watcher`、`storage_manager`、`accesstoken_service`、`multimodalinput`
  （表结构已支持，`gen_service_table.py` 的 SERVICES 加条目即可）；
- appspawn 依赖：/dev/pids (cgroup pids) 挂载、/mnt/sandbox 目录、sandbox 配置；
- 图形：先离线验证 DBY DRM/VDI 四色条原型（task-13），再接 composer/render；
- 每个新增服务仍沿用本文件"每服务一行证据"的模板。
