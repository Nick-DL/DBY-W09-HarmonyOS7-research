# harness-v2：每次实机测试的节省时间评估

数据来源：`outputs/flash-readiness/test-h7-*.log`（79 场有 `RESULT=` 的 recovery 测试，2026-11-07 23:00 — 2026-11-08 17:06）。

## 1. 现状基线（实测）

| 指标 | 实测值 | 说明 |
|---|---:|---|
| 有 RESULT 的测试数 | 79 | 其中 78 返回 android、1 timeout |
| 回 Android 耗时中位数 / 均值 / 最大 | **223 s / 195.8 s / 326 s** | `RESULT=android after Ns` |
| 最近 10 场（ds59-ds70，280s deadman） | **322-326 s** | 当前稳态 |
| 相邻两次测试开始间隔中位数 | **397 s** | 含刷写、等待、人工拉取与准备下一镜像 |
| 单场人工分析动作（现状） | 10-20 条 adb/su cat + 每场 1 个 `pull_dsNN.sh` + 1-2 个 `analyze_dsNN.py` + 手工 grep | 见 `work/lead-analysis/` 的 ds1…ds70 脚本 |

结论：**当前每回答 1 个问题约 1 场启动 = 325 s 设备时间 + 数分钟人工分析**；
稳态一场从开始到下一场开始约 397 s。

## 2. 三类节省来源

### 2.1 更短 deadman（每场固定节省）

`h7_preinit` 的 `early_deadman(280)` 是"H7 测试窗口结束后自动重启回 Android"的定时器，builder 可改为任意值。

| 模式 | deadman | 预计回 Android（deadman + ~45 s Android 启动，按实测） | 相对现状 325 s 节省 |
|---|---:|---:|---:|
| `00-smoke-fast`（验证 harness/快测） | 60 s | ~105-120 s | **~205-220 s（3.4-3.7 min）** |
| `h7-mp1` 常规多探针 | 150 s | ~195-210 s | **~115-130 s（约 2 min）** |
| 保持现状（研究晚段） | 280 s | ~325 s | 0 |

### 2.2 一张镜像回答多个问题（最大头）

现有工作方式：一个候选镜像 = 一次启动 = 回答 1 个问题（ds1…ds70 共 ~70 个候选镜像）。
harness-v2 一张镜像可带 4-8 个定时探针（SNAP / STAT / CAT / param set+get / open binder / LS / EXEC_H7），
示例计划 01 一次回答：

1. H7 二次启动是否到达（STAT + SNAP + marker）
2. `/usr` 挂载布局（MOUNTS）
3. param 工具是否可用（EXEC_H7 param set）
4. param 回读是否成功（EXEC_H7 param get）
5. binder 设备能否 O_RDWR 打开（OPENRW）
6. PID1 当时状态（READPROC）
7. param 触发后 H7 init 是否产生 ServiceStart（param set + 后续 SNAP + kmsg 时间线）
8. samgr 是否被标 invalid（后续 SNAP + kmsg）

若一个课题原本需要 3 场（3 个镜像），现在 1 场即可 ⇒ **设备时间从 3×325 s 降到 1×210 s，节省 ~13 分钟/课题**。
若按"问题等价数"折算：当前 30 场预算 ≈ 30 个问题；按每场 4 个独立探针估算，
30 场 ≈ **120 个问题等价**（约 4 倍测试预算）。

### 2.3 一键证据流水线（每场人工时间）

现状每场：手工执行 pull 脚本（10-20 条 adb/su）+ 多个分析脚本 + 人工 grep；
harness-v2：`collect_and_report.ps1 -Tag <tag>` **一条命令**，内容：

- 1.5 s 轮询开始（比现有 3 s 早）；
- `/cache/h7-bringup` 用 **1 次 adb round-trip** 整体拉回（tar 流），失败才退回逐文件；
- 自动生成 `report.md`（探针表/kmsg 时间线/HiLog 统计/进程快照/param/屏幕 PNG/verdicts/下一步建议）
  + `findings.json` + `screen.png` + `procs.csv` + `kmsg-events.txt` 等。

按现有 `pull_dsNN.sh`+`analyze_dsNN.py` 的实际规模，**每场可省 5-12 分钟人工**；报告生成本身约 5-10 s
（ds59 的 0.8 MB kmsg + 0.6 MB snap + 3 MB ppm 实测离线分析 ~6 s）。

### 2.4 更早/更少等待的细节

| 优化 | 预估节省 | 备注 |
|---|---:|---|
| `collect_and_report.ps1` 用 1.5 s 轮询 + 立即拉取 | 5-15 s/场 | 不改变设备行为 |
| 单次 tar 拉取替代 ~15 次 `su -c cat` | 10-30 s/场 | 网络/USB 越好收益越大 |
| Android 侧 `param get` 回读（可选） | 免除一次 H7 boot | 仅在 Android 环境有 param 工具时 |
| 链式执行 runner→collector | 减少人工切换 | 一条命令链路 |
| **不采用**：`fastboot boot`、写下 boot/ramdisk/dtbo/super/userdata | — | 任务约束明确禁止 |
| **不采用**：initrd 内起 adbd 走 USB 拉取 | — | 复杂度高、风险大，收益被 tar+早期拉取覆盖 |

## 3. 30 场预算下的合计估算（保守口径）

假设剩余测试预算 30 场，原先"每场 1 问、325 s、人工 8 min"：

| 方案 | 设备时间 | 人工时间 | 可回答问题数 |
|---|---:|---:|---:|
| 现状 30 场 | 30×325 s ≈ 2 h 43 min | ~4 h | 30 |
| harness-v2：10 场多探针 + 其余快测 | 10×(150s+45s) + 20×(60s+45s) ≈ 54 min | ~0.3-0.5 h（自动报告） | 按每场 4 探针保守 ≈ 40-55 |
| 节省 | **≈ 1 h 49 min（-67%）** | **≈ 3.5 h（-88%）** | 预算等效提升 ~1.5-2 倍 |

如果课题适合"每场 6 探针"（计划 02/03 风格），同样 30 场可覆盖 100+ 问题等价，等效预算提升 ~3-4 倍。

## 4. 实测校准方法

每场测试后 `test-h7-<tag>.log` 记录 `RESULT=android after Ns`，`collect_and_report.ps1` 的
`report.md §8` 会解析它和 deadman；建议每轮记录：

```
tag, deadman, RESULT elapsed, 探针数(plan steps), collector 拉取耗时(pull.log), 人工耗时估计
```

两三轮后即可用上表公式校准。注意设备时间下限 ≈ deadman + Android 启动（实测 ~45 s），
deadman 不建议低于 60 s（H7 init/param 触发链路在 20-30 s 才齐备；计划 00 已按此设计）。
