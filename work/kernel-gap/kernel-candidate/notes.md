# task-15 笔记：候选内核 recovery 通道集成（内核补丁刷入方案）

日期：2026-11-08。作者：kernel-patcher。
**状态：离线产出，未刷写、未重启设备。** 主方案与命令见 `outputs/kernel-h7-port/FLASH-PLAN.md`（本目录有副本）。
核心结论：**recovery 分区通道优先**——把候选内核替换进原厂 `recovery.img` 的 kernel 段，只刷 recovery，
boot/ramdisk/dtbo 完全不动；回滚 = 刷回原厂 recovery.img（整份备份已随包，哈希 `95641758…`）。

## 1. 产物（均在 `outputs/kernel-h7-port/kernel-candidate/`）

| 文件 | 大小 | sha256 |
|---|---|---|
| `recovery-patched-kernel.img`（主交付） | 100,663,296 | `4c7cf2a7eb6820c9f15cb01b44b5cb73033ff1f8cccc708f53ff20aa00b3160a` |
| `boot-candidate.img`（备选） | 100,663,296 | `4d6bc4c5a71ce98670eaa9c7b13cc4cf3c96ca3a2739a023222be5264c2077c1` |
| `stock/recovery-factory.img`（原厂整份备份，勿覆盖） | 100,663,296 | `956417584d2deb409761316f262732859e356a15cb5fe85436df3d5f141c5548` |
| `artifacts/Image.gz` | 22,239,120 | `dd90233dda66c87d3d8f3cc6f886d912ed706139571652cd56a979b1a291a00f` |
| `artifacts/System.map` | 7,414,315 | `f247755cb1f1ad3cce1ebc565c510b8c7842c538db581c443b8d9b3b782b7ae8` |
| `tools/binder_feature_probe`（静态 aarch64 probe） | 4,128 | 见 `SHA256SUMS` |

原厂 boot 备份（未动）：`outputs/baseline-20261107/boot.img` = `678e06c999c95590cd1aaca4ff0760e75a08d671b40afe9dce23e482ad9e6163`。
完整清单：`kernel-candidate/SHA256SUMS` + `manifest.json`；构建/校验报告：`kernel-candidate/reports/*.json`
（`recovery-patched-build.json`、`boot-candidate-build.json` 均 `VERIFIED=true`）。

## 2. 镜像构造与只读校验（已通过）

原厂 `images/recovery.img` == 设备备份 `recovery.live.img` == 包内 `stock/recovery-factory.img`（100,663,296 B，`95641758…`）。
构造策略（`scripts/build_boot_candidate.py`，"header 自洽 core + 固定 tail"）：

- header v2 / page 4096 不变；**只把 offset 8..11 的 kernel_size 改为候选值 22,239,120**，其余 header 字节（含 cmdline 512 B）逐字节一致；
- kernel 段 = 候选 `Image.gz`（gzip magic `1f8b`，sha256 `dd90233d…`）；
- embedded ramdisk 按新 kernel_size 推出的偏移放置，内容 = 原厂 stub（sha256 `a4b94ff6…`）——实际 initrd 来自 `recovery_ramdisk` 分区；
- 原厂 tail（DTB 块、内嵌 vbmeta、AVB footer）从固定绝对偏移 22,781,952 起**逐字节保留**（DTB magic 偏移列表与 stock 完全一致，
  AVB footer 仍在分区最后 64 B、逐字节一致）；总大小保持整分区 100,663,296 B。

校验点：kernel gzip/sha、ramdisk sha 不变、cmdline 不变、tail/Dtb/AVB 位置与内容不变、大小不变、`VERIFIED=true`。
（对比：旧 `build_kernel_bootimg.py` 会 compact 重排，把 tail 整体前移 8 KiB；K1 历史实验用的正是旧脚本，9 s 落入 fastboot，
本方案已消除该结构性变量。K1 用的是另一版内核 `kernel-compilecheck-20261107/Image.gz`，非本次候选。）

## 3. 通道评估（为什么 recovery 优先）

| 通道 | 结论 | 证据 |
|---|---|---|
| `fastboot boot` | 不可用 | 自定义与原厂 boot.img 均被拒：`Failed to load/authenticate boot image: Load Error`（`outputs/flash-readiness/ramboot-*.log`） |
| 仅刷 `recovery_ramdisk` | 不能测内核 | 内核在 `recovery.img` 分区；H7 现有迭代都跑在原厂 recovery 内核 |
| **刷 `recovery`（主方案）** | **可测内核、风险最低** | recovery.img 含 kernel；boot 不动；回滚即刷回原厂整份备份。header-flip 控制实验证明改过的 recovery 镜像仍能启动（92 s 无 adb/fastboot = 原厂 recovery UI）；K1 证明自定义 recovery 镜像可被 ABL 加载/尝试启动 |
| 刷 `boot`（备选） | 可测但风险最高 | boot 唯一正常启动路径；用户已授权，仅在 recovery 验证通过后考虑 |

## 4. H7 环境可验证的内核接口（对应 Lead 问题 3c）

| 接口 | 在 recovery/H7 环境怎么验 | 期望信号 | 局限 |
|---|---|---|---|
| **内核 UTS/构建** | H7 preinit/kmsg diag 里内核启动日志首行；或 recovery 下 `cat /proc/version`（若 adb/shell 可用） | `Linux version 4.19.157-perf+ ... 2026年11月构建`（候选构建时间，区别于原厂 2024-05-21） | 依赖 diag 是否落盘到 `/cache`；Android boot 通道可 `uname -a` 直接看 |
| **BINDER_GET_SENDER_INFO (b/32)** | ① 直接：静态 probe（`tools/binder_feature_probe`）在 H7 环境执行 → `BINDER_FEATURE_SET mask` bit2=1（`PATCH-0001-OK`）；需把 probe 放进 H7 可执行路径（overlay upper 或 initramfs，由 Lead 的 H7 构建流程决定）；② 间接：H7 libipc 事务路径会调用 b/32，观察 SetContextObject/samgr 等 IPC 行为是否改善 | bit2 置位；或 H7 服务推进比 stock 内核更远 | 若 probe 无法进入 H7，则只能用间接行为/启动通道验证；Android boot 通道可 100% 直接验证 |
| **binderfs** | H7 preinit 现有 `mount("binder")`+symlink `/dev/binder` 日志 | 挂载成功、binder fd 打开成功（与 stock 一致） | 候选内核保持 `ANDROID_BINDERFS=y`，预期不变 |
| **cgroup pids/device** | H7 init 挂载 cgroup 时 `/proc/cgroups` 可见 pids/devices；probe 直接打印；或 H7 日志中 cgroup 挂载错误减少 | `/proc/cgroups` 含 pids/devices；H7 cgroup 相关错误下降 | H7 cgroup 挂载在二阶段日志里，需诊断通道 |
| **DRM master uid（3036/3041/1003）** | 只能在 H7 render/composer 真正开始用 DRM 时验证（图形阶段） | uid 图形进程 SET_MASTER 成功、可 modeset | recovery preinit 阶段不触发；可先用 `System.map`/源码确认补丁在 |
| **msm_gem flush** | 只能在 H7 渲染经 PRIME/KGSL 输出时验证（图形阶段，视觉正确性） | H7 合成画面无 64B 黑段/撕裂 | 同上；静态以 `msm_gem_flush_new_pages` 符号确认 |

补充：**boot 备选通道是最直接的内核 ABI 验证环境**（正常系统 adb+root）：`uname -a`、`zcat /proc/config.gz`、
`cat /proc/cgroups`、probe 直跑。因此建议 recovery 通道先验证"内核能启动 + H7 流程推进"，boot 通道验证 ABI 语义。

## 5. 建议的执行顺序（由 Lead 执行，需用户确认）

1. Stage R-A：patched recovery + **原厂 recovery_ramdisk** → 验证候选内核能启动 recovery（原厂 UI 出现）。
2. Stage R-B：patched recovery + 最新 H7 测试 ramdisk → 跑 1–2 轮 H7 流程，对照 stock 内核历史日志（重点看二阶段推进/新 oops）。
3. 回滚：刷回 `stock/recovery-factory.img`，校验 `recovery=95641758…`、`boot=678e06c9…`、`recovery_ramdisk` 记录值；
   重启正常系统。
4. （可选）Stage B：boot-candidate.img + probe，做直接 ABI 验证后回滚 boot。

## 6. 已知不确定性与风险

1. **候选内核能否启动**：工具链 clang 10→21、config 17 项差异（5 项目标 + 4 项 carry + 工具链/私有残留）；K1 历史失败提示
   需谨慎，但其镜像重打包方式（compact tail）与本方案不同，且用的不是本次 Device-config 内核。
2. **AVB 签名失效**：patched 镜像保留原厂 AVB footer 但哈希不匹配；依赖"解锁 + 主 vbmeta flags=3 + ABL 对 recovery 不硬拒绝"
   （header-flip 实验支持）。设备若重新上锁/启用验证，会被拒绝且无法重签（无华为私钥）。
3. **recovery 通道 ≠ boot 常驻稳定性**；boot 常驻需 Stage B 及后续长测。
4. boot 通道风险：唯一启动路径、OEM 模块加载/CRC；但两分区独立，boot 失败不影响 recovery 回滚能力。
5. 若后续改内核 config/补丁，必须重跑 `build_recovery_patched.sh` 并更新 manifest/SHA256SUMS。

## 7. 复现/复核命令（WSL root，全程离线）

```bash
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/kernel-gap/kernel-candidate/scripts
# 重建 patched recovery + 校验 + 更新 manifest（从固件原厂 recovery.img）
bash build_recovery_patched.sh
# 只读解析任一 boot/recovery 镜像
python3 parse_boot_image.py <img>            # 打印 ANDROID! 头、kernel/ramdisk/tail 偏移与 sha、AVB/DTB 扫描
python3 config_diff.py <device.config> <candidate.config> out.json
```
生成的内核候选本体由 `work/lead-analysis/kernel-gap/scripts/16_build_candidate_kernel.sh` 构建
（日志 `work/lead-analysis/kernel-gap/data/candidate-kernel-build.log`，`CANDIDATE_BUILD_EXIT_CODE=0`）。

## 8. 合规声明

- 全程只做离线文件制作与只读校验；**没有**执行 fastboot/adb 写操作、没有重启设备、没有修改 `work/boot-image` 源码。
- 原厂 recovery/boot 备份均保留且未被覆盖（`stock/recovery-factory.img`、`outputs/baseline-20261107/boot.img`）。
- 实际刷入由 Lead 在获得用户确认后执行，命令与回滚步骤见 `outputs/kernel-h7-port/FLASH-PLAN.md`。
