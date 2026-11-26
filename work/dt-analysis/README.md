# work/dt-analysis — DBY-W09 设备树 / boot.img / dtbo.img 分析脚本

可复跑入口（按顺序）：

```bash
R=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/dt-analysis
wsl -d Ubuntu -u root -- bash   $R/build_dtb_dtbo.sh      # 1. 编译 base DTB + 9 个 DBY overlay
wsl -d Ubuntu -u root -- python3 $R/analyze_images.py     # 2. boot.img / dtbo.img 结构解析 + 抽取
wsl -d Ubuntu -u root -- python3 $R/dt_facts.py           # 3. 事实表 dt-facts.json
wsl -d Ubuntu -u root -- python3 $R/compare_final.py      # 4. entry↔变体映射、预测 DT vs live DT
wsl -d Ubuntu -u root -- bash   $R/finalize_outputs.sh    # 5. 清理 + dts 导出 + SHA256SUMS
```

依赖：
- WSL Ubuntu，clang 21（`/usr/bin/clang`）、`dtc`/`fdtoverlay` 1.7.2（apt device-tree-compiler，已存在）、python3；
- 内核源码 `/var/tmp/matepad11-kernel4-reference`（只读）；
- 只读参考 config `/var/tmp/matepad11-kernel4-compilecheck/.config`（复制到新 O= 目录）；
- 新构建目录 `/var/tmp/matepad11-dt-build`（脚本自动创建；**不会**修改 compilecheck 目录或源码）。

| 脚本 | 作用 |
|---|---|
| `build_dtb_dtbo.sh` | 主构建。base DTB 用内核自带 dtc 1.4.6（与固件 boot.img 尾部逐字节相同）；overlay 用系统 dtc 1.7.2（与固件 dtbo entry 结构一致）。对照产物在 `/var/tmp/matepad11-dt-build/dtb-kernel-dtc/` |
| `analyze_images.py` | 解析 boot header v2、kernel/ramdisk/second、boot.img 尾部 4 个追加 FDT、AVB footer；解析 dtbo.img（BE 头 + 9×32B 表项）并抽取全部 FDT 到 `outputs/dt-analysis/extracted/` |
| `dt_facts.py` | 汇总报告中所有数字：header 字段、DT block、MP_DATA、dtbo 表、live DT root/rootparam、编译哈希、源码差异清单 → `outputs/dt-analysis/dt-facts.json` |
| `compare_final.py` | dtbo entry → board-id → DBY 变体 → 源码路径映射；`fdtoverlay` 合并 base+overlay 并与 live DT 做节点/属性语义比对 → `outputs/dt-analysis/final-comparison.json` |
| `finalize_outputs.sh` | 删除被取代的中间 JSON、导出可读 dts、刷新 `outputs/dt-analysis/artifacts/SHA256SUMS.txt` |
| `extract_and_merge.py` | 抽取 boot.img 尾部 base FDT + 测试 fdtoverlay 合并（早期侦察） |
| `compare_live.py` | 手工版"预测最终 DT vs live DT"比对（早期侦察，结论已并入 compare_final.py） |
| `overlay_structure.py`、`probe_targetless.py`、`probe_frag_targets.py` | overlay fragment/target/fixups 结构侦察（定位 dtc 版本差异） |
| `test_dtc_versions.sh`、`test_base_dtc.sh` | 证明 base DTB 双 dtc 版本均字节复现、overlay 需 dtc≥1.7 语义 |
| `recon_dts*.sh`、`recon_variants.sh`、`recon_build.sh`、`recon_dby_copies.sh`、`recon_final_probes.sh` | 只读侦察：DBY 源码树、Makefile 接入、board-id 映射、镜像哈希、MP_DATA/live 节点 |
| `probe_details.py`、`probe_boot_detail.py` | 早期 boot/dtbo 细节探测（含 AVB footer、kernel 解压、cmdline） |

输出目录：`outputs/dt-analysis/`（报告 `dtb-dtbo-analysis.md`、`artifacts/`、`extracted/`、`dts/`、`build-logs/`、`*.json`）。
