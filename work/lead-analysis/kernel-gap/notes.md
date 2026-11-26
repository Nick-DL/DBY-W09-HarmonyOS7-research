# task-10 笔记：H7（WKI-W10，5.10 供体）与 DBY-W09（4.19.157）内核接口差距审计

日期：2026-11-08。范围：**只做离线静态分析**（H7 供体 ELF/配置 + DBY 运行内核 config/kallsyms + DBY 4.0 源码），
未修改 `work/boot-image` 源码、未刷写/重启设备、未写任何设备分区。
产出目录：`work/lead-analysis/kernel-gap/`（本目录）。归档数据在 `data/`，可复跑脚本在 `scripts/`。

## 1. 审计对象与环境事实

| 项 | 事实 | 证据 |
|---|---|---|
| 目标内核 | DBY-W09 运行内核 `4.19.157-perf+ #1 SMP PREEMPT Tue May 21 16:18:56 CST 2024`，clang 10.0.7 | `outputs/baseline-20261107/kernel.txt` |
| DBY 内核配置（运行） | 设备 `/proc/config.gz` 快照 | `outputs/baseline-20261107/kernel.config`（194 KB） |
| DBY 运行内核符号 | 设备 `/proc/kallsyms` 名称快照（163,694 个符号，地址已过滤为 0） | `work/current-kallsyms.txt` |
| DBY 源码 | 4.19.157 DBY 4.0 源码（git `work/dby4-kernel-reference`，HEAD `eb8c37cfb`；WSL `/var/tmp/matepad11-kernel4-reference`） | `git -C work/dby4-kernel-reference log` |
| H7 供体 | WKI-W10 全套镜像；本机已取 system/vendor/chip_prod/sys_prod 的挂载副本 | `/var/tmp/w10sys`、`/var/tmp/w10mnt-vendor`、`/var/tmp/w10mnt-chip_prod`、`/var/tmp/w10mnt-sys_prod` |
| 现有实机进度（Lead 记录） | H7 二阶段 init 在 recovery 通道稳定运行 280 s；param 工具/触发器/服务解析可用；binderfs 以 fstype `binder` 挂载成功；DRM legacy+atomic 双 plane 可上屏；SELinux policy.31 加载后崩溃已用 stub 绕过；PMIC watchdog bark 已用 neutralise watchdog.cfg 解除 | `outputs/reports/H7-ROUND*.md`、`PLAN-v2-30TESTS-*.md` |

**测试通道**：当前实机测试只替换 `recovery_ramdisk`，内核仍是 `recovery.img` 分区内原厂 recovery 内核；
若采用内核补丁，需要写 `recovery` 分区（用户已授权范围）——本审计不执行、只给出构建与验证方法。

## 2. 方法（可复跑）

1. **H7 需求抽取**：扫描 32,255 个 H7 二进制/库（system/bin、system/lib64、vendor/bin、vendor/lib64、
   chip_prod、sys_prod）与 758 个配置文件，正则抽取 `/dev/…`、`/proc/…`、`/sys/…` 路径与文件系统类型 token，
   聚合为 4,481 个不同路径。
   脚本：`scripts/05_extract_h7_requirements.py` → `data/h7-path-requirements.{json,tsv}`、`data/extract.log`。
2. **H7 关键面复核**：针对 cgroup、watchdog/hungtask、PSI、dma_heap、hvb/pstore/fuse/ashmem、display/GPU、
   HDF hcb、keyring/fscrypt 做二次定向 grep。
   脚本：`scripts/09_targeted_h7_hits.sh` → `data/h7-targeted-hits-clean.txt`。
3. **桌面关键件定位**：对 samgr/render_service/appspawn/sa_main/hdf_devmgr/ueventd/watchdog_service 等
   逐一列 `DT_NEEDED` 与 `strings` 中的内核路径；确认 `libdmabufheap`、显示/输入 HDF 适配库、Kirin 专用库。
   脚本：`scripts/11_desktop_chain_hits.sh` → `data/h7-desktop-chain-hits-clean.txt`。
4. **DBY 侧事实**：解析运行 config（config 符号）、kallsyms（真实符号）、4.0 源码（驱动文件/结构）、
   以及既有设备快照（`/proc/filesystems`、`/dev/dri`、input 设备、fstab）。
   脚本：`scripts/06_inventory_dby.py`、`scripts/07_probe_dby_nodes.sh`、`scripts/10_crosscheck_dby.sh`、
   `scripts/12_final_crosscheck.sh`、`scripts/13_last_facts.sh`
   → `data/dby-kernel-facts.{txt,json}`、`data/dby-config-crosscheck-clean.txt`、
   `data/final-crosscheck-clean.txt`、`data/last-facts-clean.txt`。
5. **归类与优先级**：42 项逐项分类 A/B/C/D（见 `gap-table.md`）；最小内核补丁集见 `minimal-set.md`；
   风险见 `risks.md`。数据来源/证据均落在 `data/`，文中引用的 H7 二进制路径均为供体镜像内路径。

## 3. 主要结论（先看这段）

1. **DBY 4.19 华为内核的覆盖面比预期好得多**：42 项中有 **24 项已有**——binder/binderfs + access_token、
   selinuxfs（内核支持 policy v31）、cgroup v1 主流控制器、PSI、PID/USER/NET/UTS/IPC namespace、memfd/seccomp/bpf、
   DRM/KMS + KGSL、evdev/uinput/uhid、ION、overlay/erofs/tmpfs、**f2fs（Huawei 改名 `CONFIG_HW_F2FS_FS=y`）**、
   dm-verity、ashmem、fuse、rtc/thermal/zram、hungtask userlist、dsm/dubai/bbox 等。
   （此前"DBY 没有 f2fs/PSI"一类判断是只按 `CONFIG_F2FS_FS`/`CONFIG_PSI` 猜名导致的误判，本次已用
   `/proc/filesystems` 与 kallsyms 纠正。）
2. **真正"必须改内核"的只有 5 项**（`C` 类），其中 3 项补丁已在本项目构建产物中现成可用：
   - `BINDER_GET_SENDER_INFO`（b/32）+ feature bit2 —— H7 libipc 直接调用，DBY 返回 -EINVAL；
   - DRM `SET/DROP_MASTER` 对 UID 3036/3041/1003 放宽 —— H7 composer/allocator/render 以非 root 运行；
   - `msm_gem` 新页缓存 flush —— H7 经 PRIME/KGSL 渲染时的显示正确性（Samsung A29 同类黑块问题）；
   - `CONFIG_CGROUP_PIDS=y`（H7 init/appspawn/libcgroup_sched 使用 `/dev/pids`）；
   - `CONFIG_CGROUP_DEVICE=y`（sandbox 设备隔离，可与上一条一起加）。
   **不需要**的内核改动：param 驱动（任务-7 已证明是用户态 tmpfs 目录）、hguard/watchdog 伪造节点
   （应继续用户态 neutralise，伪造反而有 PMIC bark 风险）、SELinux 策略（内核 v31 已支持，问题在策略内容）、
   HMFS（公开源码不可编译，当前 f2fs workaround）。
3. **10 项"缺但可 stub"**：hguard、标准 `/dev/watchdog`、Kirin oeminfo/security_info 等节点、pstore/pmsg、
   gpu_memory 类 proc 统计、Kirin 触摸节点（可改用 H7 自带通用 HDF input）、fuse 节点补齐等——
   全部可用现有手段（overlay cfg、LD_PRELOAD、preinit mknod、neutralise cfg、改用通用 HDF 驱动）解决，不必动内核。
4. **3 项"需用户态适配"（本审计的内核侧结论之外）**：Kirin 显示 composer/gralloc、Kirin GPU（H7 Maleoon vs DBY
   Adreno/KGSL）、HMFS /data。这三项是进桌面的真正工作量与最大风险，参见 `minimal-set.md` 与 `risks.md`。
5. **dma_heap 不是首帧桌面的必需内核项**：H7 桌面核心二进制（render_service/samgr/appspawn/display buffer HDI）
   未直接使用 `/dev/dma_heap/*`；使用方是 Kirin gralloc、perf/camera/chipset 库。优先做用户态
   `libdmabufheap → ION` shim 或显示 buffer 适配层（用 DBY 已有 ION/PRIME）；内核回移 5.6 dma-buf heaps 放 P2。
6. **内核补丁 0001/0002/0003 与设备配置的关系（重要）**：现有 `outputs/kernel-h7-port/` 的 Image.gz 构建配置里
   `CONFIG_ANDROID_BINDERFS=n`，而**当前 recovery preinit 依赖 binderfs 挂载（fstype `binder`）**；
   下一版用于实机测试的 recovery 内核应**保持 `BINDERFS=y`**（见 minimal-set 的配置清单），否则需同步改 preinit
   的 binder 建立方式。切勿直接拿旧 Image.gz 去测而不同步 preinit。

## 4. 证据分级与局限

- **【B】二进制证据**：H7 ELF 的 strings/反汇编/DYNSYM/DT_NEEDED（可复跑脚本 + data 文件）。
- **【C】配置/符号证据**：DBY 设备 `/proc/config.gz`、`/proc/kallsyms`、`/proc/filesystems`、源码文件/结构。
- **【L】Lead 实测记录**：`outputs/reports/H7-ROUND*.md` 中的设备行为（本审计引用，不重复验证）。
- **【S】推测/待验证**：例如"b/32 是否能解开 SetContextObject 失败"、"dma_heap 后续是否被 media 用到"、
  "HMFS 缺失对 H7 storage_daemon 的影响"，均已在表中标注为需实机/后续验证。
- **局限**：未在设备上跑任何新镜像；H7 侧为静态证据；运行 config/kallsyms 是 11-07 的快照；
  H7 桌面链的最终形态（尤其显示 composer 适配方式）尚未定稿，会影响 C/D 类边界。

## 5. 目录索引

```
work/lead-analysis/kernel-gap/
├── notes.md              # 本文件
├── gap-table.md          # 42 项对照表（人读）
├── gap-table.json        # 同表机读
├── minimal-set.md        # 进桌面"必须补"最小内核集 + 构建/离线验证方法
├── risks.md              # 风险与决策点
├── README.md             # 快速索引/复跑顺序
├── data/                 # 原始/中间证据（json/tsv/txt + 抽取 log + H7 配置副本）
└── scripts/              # 01–15 可复跑脚本
```
