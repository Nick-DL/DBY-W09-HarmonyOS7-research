# task-10 快速索引：H7 × DBY 4.19 内核接口差距审计

任务：H7（WKI-W10，HarmonyOS 7，5.10 供体）用户空间在 DBY-W09（4.19.157-perf+，HarmonyOS 4.3 底包）
的内核接口差距审计，目标给出"进桌面必须补/可 stub/已有"三类清单与最小集合，并给不刷机的静态/离线验证方法。

**本次审计未修改 `work/boot-image`、未刷写/重启设备。**

## 读哪里

| 文件 | 内容 |
|---|---|
| `notes.md` | 范围/方法/环境事实/主要结论/证据分级（先读这个） |
| `gap-table.md` | 42 项完整对照表（含 H7 证据、DBY 证据、A/B/C/D 分类、P0–P3 优先级、建议） |
| `gap-table.json` | 同表机读版（脚本/看板可直接消费） |
| `minimal-set.md` | **进桌面必须补的最小内核集**（3 补丁 + 2 配置）、离线构建与验证清单、用户态前置条件、不要改内核的项 |
| `risks.md` | 12 条风险 + 决策点（给 Lead 的下一步选择） |
| `data/` | 原始证据：H7 路径抽取（json/tsv）、定向命中、桌面链证据、DBY config/kallsyms 对照、H7 配置副本、构建日志/哈希 |
| `scripts/` | 01–16 可复跑脚本（证据抽取 → 对照 → 最小集构建） |

## 一眼结论

- 42 项中 **24 项 DBY 已有**、**10 项可用户态 stub**、**5 项需内核补丁/配置**、**3 项需用户态适配（非内核）**。
- 需内核：`BINDER_GET_SENDER_INFO(b/32)`、DRM master 放宽 UID{3036,3041,1003}、`msm_gem` 新页 flush、
  `CONFIG_CGROUP_PIDS=y`、`CONFIG_CGROUP_DEVICE=y`。前三个补丁本仓库已有并已离线构建通过（任务-4/7）。
- 不要改内核：param（用户态 tmpfs 目录）、SELinux 策略（内核已支持 v31）、watchdog/hguard 假节点
  （PMIC bark 风险）、HMFS（公开源码不可编译，f2fs 替代）、Kirin 显示/GPU 节点（属用户态适配）。
- 关键坑：下一版 recovery 内核必须保持 `CONFIG_ANDROID_BINDERFS=y`（当前 preinit 依赖 binderfs 挂载），
  不要直接沿用旧 `BINDERFS=n` 的 Image.gz。

## 复跑顺序（WSL，root）

```bash
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/kernel-gap/scripts
bash 04_layout_check.sh                       # 供体挂载/目录
python3 05_extract_h7_requirements.py         # H7 全量路径抽取（约 2–4 分钟）
python3 08_reduce_h7_findings.py              # 归并节点族
bash 09_targeted_h7_hits.sh                   # cgroup/watchdog/psi/dma_heap...
bash 11_desktop_chain_hits.sh                 # 桌面关键件 + H7 配置
python3 06_inventory_dby.py                   # DBY config/kallsyms/source 事实
bash 07_probe_dby_nodes.sh && bash 10_crosscheck_dby.sh && bash 12_final_crosscheck.sh && bash 13_last_facts.sh
python3 14_binder_evidence.py                 # binder ABI 证据
python3 15_emit_gap_table.py                  # 生成 gap-table.md/json
bash 16_build_candidate_kernel.sh             # 离线构建最小集内核候选（增量，约 5–10 分钟）
```

## 产物（最小集内核候选，离线、未刷机）

- 构建脚本：`scripts/16_build_candidate_kernel.sh`
- O= 目录：`/var/tmp/matepad11-kernel4-kgapbuild`（从既有 h7build 增量复制；未触碰任何归档目录）
- **构建结果（2026-11-08，exit=0）**：Image.gz 22,239,120 B，sha256
  `dd90233dda66c87d3d8f3cc6f886d912ed706139571652cd56a979b1a291a00f`；UTS `4.19.157-perf+`；
  config 生效 `BINDER_SENDER_INFO=y / CGROUP_PIDS=y / CGROUP_DEVICE=y / ANDROID_BINDERFS=y`；
  System.map 抽查 K2/K3/K4/K5 符号全部命中。
- 日志/哈希/摘要：`data/candidate-kernel-build.log`、`data/candidate-build-exit.txt`、
  `data/candidate-kernel-hashes.txt`、`data/candidate-kernel-summary.md`
- 说明：该候选**仅验证可编译与配置/符号正确**，尚未在设备上启动，也尚未与 preinit/H7 用户空间联调；
  是否装入 recovery.img 由 Lead 决定。
