# harness-v2 — DBY-W09 H7 bring-up：省重启的多探针与一键证据流水线

目的：把"**一张镜像 = 一个问题 = 一次 ~5.5 分钟 recovery 启动**"改成"**一张镜像 = 一组按时间表执行的探针 = 一次启动回答多个问题**"，
并把每次测试后的手动 `adb` 拉取 + 多个分析脚本改成**一条命令生成结构化报告**。

约束（全部遵守）：
- 只允许由 Lead 刷写 `recovery_ramdisk`；本目录脚本**不刷机、不重启、不 `fastboot boot`**，
  不写 `boot / ramdisk / dtbo / super / userdata`。
- `build_probe_image.sh` 只读参考源码 `work/boot-image/h7/h7_preinit_vNN.c`，产物全部写在本目录 `build/` 下。
- `collect_and_report.ps1` 只对设备做**只读**操作（`getprop` / `ls` / `dd misc | strings` / `tar cf - /cache/...` / `param get`）。
- 未修改 `work/flash-session/` 下任何既有脚本；刷机仍用其中的 `run_recovery_test.ps1`（已验证的流程）。

## 1. 目录

```
work/harness-v2/
├─ README.md                      ← 本文件（用法）
├─ docs/time-savings.md           ← 每次测试节省时间的数据化评估
├─ bin/h7probe.c  + h7probe       ← initramfs 内的定时多探针执行器（静态 aarch64，无 libc）
├─ tools/
│  ├─ build_probe_image.sh        ← 打一张带探针的 recovery_ramdisk 测试镜像
│  ├─ patch_init_c.py             ← 给 h7_preinit_vNN.c 注入 probe hook + 改 deadman
│  ├─ validate_plan.py            ← 校验 probe 计划（时间/deadman/操作）
│  └─ pack_initrd.py              ← 自包含 cpio newc 打包
├─ plans/
│  ├─ 00-smoke-fast.txt           ← 60s deadman，只验证 harness 本身（先跑这个）
│  ├─ 01-example-multi-probe.txt  ← 通用"一次启动回答 ~8 个问题"
│  ├─ 02-param-trigger-sweep.txt  ← 一次启动扫多个 param 触发键
│  ├─ 03-cfg-variants.txt         ← 一次启动注入/测试多个 init cfg 变体
│  └─ cfg-samples/{a,b}.json      ← 03 用的 cfg 模板
├─ collect/
│  ├─ collect_and_report.ps1      ← 一条命令：等 Android → 拉证据 → 生成报告
│  ├─ analyze_evidence.py         ← 离线分析：kmsg/快照/hilog/param/探针/屏幕 → report.md
│  └─ (自测样例) ../runs/_selftest，见 §6
├─ build/<tag>/                   ← 生成的镜像 + patched C + manifest.json + 哈希
└─ runs/<tag>/                    ← 证据 raw/ + report.md + findings.json + screen.png + ...
```

## 2. 快速开始（Lead 使用，3 步）

```powershell
# 0) 选计划、决定 deadman（建议先 00-smoke-fast 验证 harness 能跑）
$H = "D:\MatePad11\HarmonyOS7-DBY-W09\work\harness-v2"

# 1) 构建镜像（WSL 内执行，不碰设备）
wsl -d Ubuntu -u root -- bash /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/harness-v2/tools/build_probe_image.sh `
    --tag h7-mp1 --plan /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/harness-v2/plans/01-example-multi-probe.txt --deadman 150

# 2) 刷入并等待（沿用现有已验证 runner；它会自动 fastboot 自愈）
powershell -ExecutionPolicy Bypass -File "D:\MatePad11\HarmonyOS7-DBY-W09\work\flash-session\run_recovery_test.ps1" `
    -Image "D:\MatePad11\HarmonyOS7-DBY-W09\work\harness-v2\build\h7-mp1\recovery_ramdisk-harness-h7-mp1.img" -Tag h7-mp1

# 3) 一键拉取 + 结构化报告（设备回到 Android 后执行）
powershell -ExecutionPolicy Bypass -File $H\collect\collect_and_report.ps1 -Tag h7-mp1
# 输出：work\harness-v2\runs\h7-mp1\report.md / findings.json / screen.png / procs.csv / kmsg-events.txt / summary.txt
```

两条命令也可以链式执行（runner 结束后直接分析）：

```powershell
powershell -File ...\run_recovery_test.ps1 -Image <img> -Tag <tag>; `
powershell -File ...\harness-v2\collect\collect_and_report.ps1 -Tag <tag>
```

离线重分析旧证据（不连设备）：

```powershell
powershell -File $H\collect\collect_and_report.ps1 -Tag old-ds59 -SkipPull `
    -RawDir "D:\MatePad11\HarmonyOS7-DBY-W09\outputs\candidate-h7-ds59"
```

## 3. "单镜像多验证点"怎么用

### 3.1 probe 计划格式（`plans/*.txt`）

```
tag=<输出文件名后缀>
deadman_hint=<秒，仅提示>
<时间ms>|<OP>|参数...
```

支持的 OP：

| OP | 参数 | 作用 |
|---|---|---|
| `MARK` | 文本 | 写 `probe-<tag>.log` + 同时写 `/dev/kmsg` 的 `[H7PROBE]` 标记，便于和内核日志对齐 |
| `SNAP` | 标签 | 遍历 `/proc`，输出每个进程 `PID/comm/state/ppid` + 总数（时间线快照） |
| `STAT` | 路径 | `newfstatat`：mode/size/类型/errno |
| `CAT` | 路径[|最大字节] | 读文本文件（`/proc/...`、`/usr/...`、cfg 等） |
| `LS` | 目录 | 列目录项 |
| `MOUNTS` | — | 读 `/proc/mounts` |
| `OPENRW` | 路径 | 以 O_RDWR 打开并报告 fd/errno（如 `/usr/dev/binder`） |
| `READPROC` | pid\|文件 | 等价 `CAT /proc/<pid>/<文件>` |
| `COPY` | 源(镜像内)\|目标 | 把 initramfs 里的文件写入运行中的 H7 overlay（例：注入 cfg 变体） |
| `EXEC_H7` | 超时秒\|程序\|参数... | fork + `chroot /usr` + exec H7 程序，捕获 stdout/stderr 到 `probe-exec-N.log`，记录退出码/信号/超时 |

时间基准：**探针进程启动后**的毫秒数；探针在 PID1 exec H7 `/bin/init --second-stage` 之前被 fork，
因此计划里可以写"H7 init 起来后 20 s 触发 param"这类绝对时间点。

构建时校验：**最大步骤时间 + 3000 ms < deadman**（否则报错，可 `--allow-overrun` 跳过）。

### 3.2 三种典型"一次启动多问题"

1. **时间表探针**（`plans/01`）：5s 看进程/挂载、12s 跑 param set、25s SNAP、30s open binder、50s 触发 samgr、60s SNAP、70s STAT samgr……
   ⇒ 一次启动同时回答"init 到没到、param 通不通、binder 能不能开、触发后服务起没起、挂载布局是什么"。
2. **param 触发扫**（`plans/02`）：12/18/24/36/90s 依次 set 不同 key，中间 SNAP。
   ⇒ 以前一个 key 一张镜像，现在一张镜像扫 4-6 个 key。
3. **cfg A/B**（`plans/03` + `--extra-file`）：把 2-3 个 `h7bringup.cfg` 变体一起打进镜像，探针在 H7 init
   解析 cfg 前 `COPY` 到 `/mnt/ovl/upper/system/etc/init/`，一次启动测试多个 schema。
   注意：**一个变体让 cfg 解析器中止会连带影响同 boot 内其它变体**，先跑 `plans/01` 基线再上 A/B。

示例（`--extra-file`）：

```bash
wsl -d Ubuntu -u root -- bash .../tools/build_probe_image.sh --tag h7-cfgab \
  --plan .../plans/03-cfg-variants.txt --deadman 160 \
  --extra-file .../plans/cfg-samples/a.json:/cfg-a.json \
  --extra-file .../plans/cfg-samples/b.json:/cfg-b.json
```

### 3.3 deadman 是时间预算开关

`h7_preinit` 原为 `early_deadman(280)`：H7 阶段固定 280 s 后自动重启回 Android。
builder 会把该值改成 `--deadman`（同时改 mlog），**plan 的探针必须在该时间前跑完**。
建议档位：

| 用途 | --deadman | 说明 |
|---|---:|---|
| 验证 harness 本身 | 60 | 计划 00，~105-120 s 回 Android |
| 常规多探针 | 150 | 计划 01（最大 90 s），~195-210 s 回 Android |
| 需要观察晚段（>2 min）行为 | 280 | 保持现状，探针可写到 ~240 s |

> 缩短 deadman 不影响"重启回 Android"机制（还是写 BCB/reboot），只是把等待窗口缩短；
> 若要研究 deadman 时刻附近的现象，请显式用 280。

## 4. 一键分析流水线

`collect_and_report.ps1` 做的事：

1. 1.5 s 间隔轮询 `sys.boot_completed`（比现有 runner 的 3 s 更早开始下一步）；
2. **一次 adb round-trip** 拉 `/cache/h7-bringup`（`adb exec-out su -c 'tar cf - -C /cache h7-bringup'`，
   用 `Start-Process -RedirectStandardOutput` 保证二进制安全；失败自动退回逐文件 `cat`）；
3. 额外拉：misc stage ring（`dd misc | strings`）、`getprop`、`ls -la`、可选 `param get` 回读；
4. WSL python3 运行 `analyze_evidence.py` 生成：

| 产物 | 内容 |
|---|---|
| `report.md` | 结构化报告：证据清单+哈希 / 探针结果(EXEC 表、异常) / kmsg 关键时间线 / HiLog 统计 / 进程-挂载快照 / param / 屏幕截图 / 测试 runner 结果 / verdicts / 下一步建议 |
| `findings.json` | 机器可读：verdicts、计数、文件哈希、屏幕统计 |
| `kmsg-events.txt` | kmsg 中所有关键行（ServiceStart/IsServiceInvalid/H7MLOG/H7PROBE/watchdog/panic/avc…） |
| `service-events.txt` | ServiceStart/invalid 事件（有则生成） |
| `hilog-errors.txt` | HiLog ERROR/FATAL 行 |
| `procs.csv` / `procs-summary.csv` | 最后一次进程快照 / 全时间线进程出现统计 |
| `screen.png` / `screen-preview.png` | fb-snap.ppm 转 PNG（纯 python，无 PIL 依赖）+ 全屏缩略图 |
| `summary.txt` | 控制台摘要（verdicts 一行一项） |

自动 verdicts 包括：`probe_image`、`probe_plan_done`、`h7_init_reached`、`service_start_seen`、
`service_invalid_seen`、`hilog_seen`、`h7_children_seen`、`screen_nonblank`、`early_reset`。

## 5. 构建产物（当前已生成）

| tag | 镜像 | SHA256 | 用途 |
|---|---|---|---|
| `harness-smoke` | `build/harness-smoke/recovery_ramdisk-harness-harness-smoke.img` | `281fcaee66a137d9687b16b3cfb3fc5b4def73782b3706807dc74b30d2fa2457` | 60s deadman，验证 harness |
| `h7-mp1` | `build/h7-mp1/recovery_ramdisk-harness-h7-mp1.img` | `03713fa1f10d049742ae32f924d10b8af27b00ef392e0233a624653020f0320c` | 150s deadman，通用多探针 |
| `h7-cfgab` | `build/h7-cfgab/recovery_ramdisk-harness-h7-cfgab.img` | `4e8bcb4c2ae58e2a22f666fdedb6137b48d951f68dec74c87b2d04ef737d772a` | cfg A/B 注入示例 |

每个 `build/<tag>/` 还有：`manifest.json`（哈希/命令/base 版本）、patched C、initramfs 树、`image-hash.txt`。

## 6. 已做/未做的验证

已做（本目录内，无设备）：
- `h7probe.c` 用与主 init 相同的静态编译参数编译通过（2752 B aarch64 static ELF）；
- `patch_init_c.py` 在 `h7_preinit_v63.c` 上注入成功，patched C 编译通过；deadman 与 hook 位置已核对；
- 三种镜像构建通过（cpio 内容/头字段/分区大小校验，见 manifest）；
- `analyze_evidence.py` 用真实旧证据（ds59 的 kmsg+snap、ds65 的 ppm、ds59 的 test log）离线跑通，
  产出 `work/harness-v2/runs/_selftest/report.md` 与 `screen.png`；
- `collect_and_report.ps1 -SkipPull` 离线路径跑通。

未做（按分工由 Lead 真机执行）：实机刷入/探针输出/耗时实测；`collect_and_report.ps1` 的在线拉取分支
（使用与既有脚本相同的 adb/su/tar 调用方式，但未在设备上跑过）。

## 7. 风险与注意

1. **缩短 deadman 会看不到晚段现象**：deadman 之后的 H7 行为不会被观察；研究晚段问题时用 280。
2. plan 的 `EXEC_H7` 在 H7 环境（chroot /usr）里执行 H7 程序；与现有 param helper 一样会产生 H7 侧副作用
   （param set 等），但只写 H7 的 tmpfs overlay / 内存，不写设备分区。
3. `COPY` 只写 `/mnt/ovl/upper`（tmpfs overlay）或 `/usr` 可写层，不落盘。
4. `plans/03` 的 cfg A/B 有"一个变体解析中止影响同 boot 其它变体"的风险，先跑基线再 A/B。
5. `/cache/h7-bringup` 可能残留旧文件；`report.md` 会列文件大小/哈希，`device-ls.txt` 有 mtime，
   分析时以 mtime 晚于本次 runner 启动时间为准（报告 §8 有 runner 时间）。
6. `collect_and_report.ps1` 对 `/cache` 用 `su -c tar`：若设备 root/授权环境变化会失败，会退回逐文件拉取并在 `pull.log` 记录。

## 8. 脚本参数速查

```text
build_probe_image.sh --tag <t> --plan <plan.txt> [--deadman 150] [--base <h7_preinit_vNN.c>]
                     [--extra-file <host>:/image/path ...] [--allow-overrun]
validate_plan.py <plan.txt> [--deadman 150] [--json]
patch_init_c.py --base <ref.c> --out <patched.c> [--deadman N]
analyze_evidence.py --evidence <raw-dir> --out <run-dir> --tag <t> [--image <img>] [--test-log <log>]
collect_and_report.ps1 -Tag <t> [-Image <img>] [-BootWaitSec 150] [-SkipPull] [-RawDir <dir>]
                       [-Serial DEVICE_SERIAL_REDACTED] [-ParamKeys ...] [-OutDir <dir>] [-Adb <path>]
```

## 9. 下一步建议（给 Lead）

1. 先跑 `harness-smoke`（60s deadman）确认探针落盘与 `collect_and_report.ps1` 在线拉取正常 ——
   这一轮就能把"新 harness 可用"和"一次快测试"合并；预计 ~2 分钟回 Android，比常规 5.5 分钟省 ~3.5 分钟。
2. 再用 `h7-mp1` 跑一个真正的多问题 boot；`report.md` 里的 EXEC/SNAP 表可以直接回答
   "param 通不通 / binder 开不开 / 触发后 init 有没有 ServiceStart"。
3. 收集 2-3 轮后，把仍不确定的问题写成 `plans/*.txt`，每轮尽量塞满 4-6 个探针，再按 `docs/time-savings.md`
   的估算核对实际节省。
