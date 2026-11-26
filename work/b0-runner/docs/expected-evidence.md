# B0/M1 实机验证计划与预期证据（samgr 单服务里程碑）

> **历史文档**：这是 task-14（b0-m1，samgr 单服务）的计划。M1 已由 Lead 用直连 exec
> 验证通过；多服务 M2 的最新计划见 `expected-evidence-m2.md` 与 `README.md`。

> 适用镜像：`work/b0-runner/build/image-b0-m1/recovery_ramdisk-b0-b0-m1.img`
> （sha256 `0020f44222acf8dcb004b4d306c8a3c2bb2f4fef9795f57cf5331a268318b155`，deadman 170s）
> 目标：证明"绕过 H7 init 的 SERVICE_ATTR_INVALID，由伴跑 runner 亲手 fork 的 samgr
> 能常驻、打开 binder、并写 bootevent.samgr.ready"。这是 B0 路线的 M1 里程碑。

## 0. 前置条件

- 设备已恢复原厂、运行 HarmonyOS 4.3，`boot_completed=1`；adb 可用。
- 只刷 `recovery_ramdisk`（零风险通道）；**不碰 boot/ramdisk/dtbo/super/userdata**。
- 本镜像与主线实验镜像**互斥使用**（同一次启动只能刷一个 recovery_ramdisk）。

## 1. 执行（Lead）

```powershell
cd D:\MatePad11\HarmonyOS7-DBY-W09
powershell -ExecutionPolicy Bypass -File work\flash-session\run_recovery_test.ps1 `
  -Image "D:\MatePad11\HarmonyOS7-DBY-W09\work\b0-runner\build\image-b0-m1\recovery_ramdisk-b0-b0-m1.img" `
  -Tag b0-m1
powershell -ExecutionPolicy Bypass -File work\harness-v2\collect\collect_and_report.ps1 -Tag b0-m1
```

时间线（boot 内）：0–2s preinit 挂载 → ~2s 起 `/h7probe` 与 `/b0runner` → H7 init exec →
~2–5s H7 param 服务 socket 就绪 → runner chroot、起 samgr → 探针在 12/16/20/24/28/36/42/48/52/70/76/84/96/104s
抓取证据 → 170s deadman 回 Android。预计整轮 ≈ 4.5 分钟（比 280s deadman 省 ≈2 分钟）。

## 2. 证据清单（harness-v2 拉取后检查）

目录：`work/harness-v2/runs/b0-m1/raw/cache-h7-bringup/`（harness-v2 会打包 /cache/h7-bringup）。

| # | 文件 | 应该看到 | 说明 |
|---|---|---|---|
| E1 | `b0-runner.log` | `version=1.0.0 mode=table ... inside=0`；`root-detect outside=...`；`paramservice found`（或 timeout）；`chroot ret=0`；`start name=samgr pid=<N>`；`sample name=samgr ... alive=1 binder=<>=1>`；`status ...` | runner 主证据 |
| E2 | `b0-samgr.log` | samgr/libbeget 启动日志（非空；不是立刻 `exec-fail`/崩溃栈） | samgr stdout/stderr |
| E3 | `b0-status.txt` | `svc samgr pid=<N> alive=1 binder=<>=1` | 最终状态 |
| E4 | `probe-b0m1.log` | 每个 `MARK`/`SNAP`/`CAT`/`EXEC_H7` 行；`SNAP` 中出现 `comm=samgr`（PID/state/ppid 行） | h7probe 独立证据 |
| E5 | kmsg（`h7-kmsg-ds.txt` 或 harness 抽取） | `[H7MLOG] b0runner pid=<N>`；`[B0RUN] start name=samgr ...`；`[H7PROBE]` 标记 | 时间线对齐 |
| E6 | param 回读（plan 中 `EXEC_H7 ... param get bootevent.samgr.ready`） | `true`（samgr 自己写成功）；至少不是 `Error/Forbid` | param 握手 |
| E7 | 屏幕（fb-snap） | 日志页出现 `[MINIRUN/B0RUN]` 类行（可选） | 辅助 |

## 3. 成功判据（M1，≥2 条成立）

- **S1** E1 出现 `start name=samgr` 且随后 `sample name=samgr ... alive=1 binder>=1`；
- **S2** E4 的 `SNAP` 出现 `comm=samgr`（且 ppid 与 E1 的 runner pid 一致更好）；
- **S3** E6 的 `param get bootevent.samgr.ready` = `true`。

全成立 = B0 路线可行性确立，可直接进入 P2（服务表加 hdf_devmgr → render_service → foundation → appspawn）。

## 4. 失败场景解释矩阵（按优先级排查）

| 现象 | 最可能原因 | 下一步 |
|---|---|---|
| 没有 `b0-runner.log` / 无 `[B0RUN]` kmsg | hook 未执行或 `/b0runner` 缺失/不可执行 | 检查 `b0-runner.txt`/cpio；确认 preinit 里 `[H7MLOG] b0runner pid=` 出现（preinit 日志）；若连这条都没有则镜像 hook 未生效 |
| `b0-runner.log` 只有 header，无 `paramservice found` | H7 init 没起来/param 服务没建 socket | 看 kmsg 里 H7 init 是否 exec 成功、`/usr/dev/unix/socket` 是否存在（preinit logger/snap 证据） |
| `paramservice timeout` 后 samgr 启动但立刻退出 | samgr 依赖 param 初始化 | 看 `b0-samgr.log` 首 30 行；若 libbeget 报 connect/param fail → 确认 H7 init 版本/param 服务是否在当前 B0 镜像里被屏蔽过度（mask_cfg_dirs 不应影响 param） |
| `exec-fail name=samgr ... errno=2` | `/system/bin/samgr` 在 chroot 后不可见（overlay/挂载问题） | 检查 runner `chroot ret=`、`/usr` 挂载；对照 preinit 的 `mount sysro/usr overlay` 日志 |
| `exec-fail ... errno=13` | 权限/文件 mode | 检查 EROFS 下 samgr 的 x 位（供体应为 0755） |
| `start name=samgr` 后 `exit name=samgr pid=N code=...` 很快出现 | samgr 自身初始化失败 | 看 `b0-samgr.log` 的报错（binder/ashmem/lib 缺失/param/SA 注册）；这属于服务环境问题，不再是 init ServiceStart 问题 |
| samgr 常驻但 `binder=0` | 打不开 /dev/binder | 检查 preinit binderfs 日志（`binderfs_mount=0`、`binder open fd=3`）、`/dev/binder` 权限；内核 binder 配置 |
| `sample ... alive=1 binder>=1` 但 `bootevent.samgr.ready` 仍 false | samgr 尚未到 SA-ready 或 param DAC 拒绝 | 延长观察（改 `--duration`/plan 时间点）；看 b0-samgr.log 是否已注册 SA；看 param 日志 |
| 设备提前复位/无法回 Android | preinit 侧问题（与本 runner 无关的已知风险） | 按主线既有流程恢复；runner 不 reboot/mount，不是首因 |

## 5. 建议同时收集（给 Lead 的决策信息）

- `harness-v2/runs/b0-m1/report.md`（自动分析）；
- `probe-b0m1.log` 中 12s–104s 的 `SNAP` 段（判断 samgr 是"一直活着"还是"起起落落"）；
- `b0-runner.log` 里 `summary`（若 runner 到过退出点）与 `exit` 行；
- 若失败：把 E1/E2/E4 三个文件 + kmsg 关键行贴给 Lead/本 agent 继续分析。

## 6. 通过后的下一步（同一骨架内扩展）

1. 在 `scripts/gen_service_table.py` 的 `SERVICES` 增加 `hdf_devmgr`（uid 3044，
   path `/system/bin/hdf_devmgr`，bootevent `bootevent.hdf_devmgr.ready`）→ 重建 runner/镜像；
2. 增加 socket 预创建能力（`OHOS_SOCKET_AppSpawn` 等），以支持 appspawn 语义；
3. 按 `work/mini-init-design/service-start-list.md` 的 P2–P5 顺序逐级推进。
