# FLASH-PLAN：候选内核刷入/验证/回滚（recovery 内核通道优先 + boot 备选）

任务：task-15（更新版）。作者：kernel-patcher。日期：2026-11-08。
**状态：本文件产出时未执行任何刷写/重启；用户已同意刷内核做测试，具体执行由 Lead 在设备上完成。**
所有镜像/哈希/解包校验均已在离线完成（脚本与报告见 §9）。

---

## 0. 一句话结论

- **推荐通道（最低风险）**：把候选内核放进 **recovery 分区**（`recovery.img` 的 kernel 段）→ 只刷 `recovery`，
  **boot/ramdisk/dtbo 完全不动**；recovery 分区一直允许反复刷写，回滚 = 刷回原厂 recovery.img（整份备份在包内）。
- 候选镜像已构建并只读校验通过：
  - `outputs/kernel-h7-port/kernel-candidate/recovery-patched-kernel.img`
    **sha256 `4c7cf2a7eb6820c9f15cb01b44b5cb73033ff1f8cccc708f53ff20aa00b3160a`**（100,663,296 B）
  - 原厂 recovery 备份：`outputs/kernel-h7-port/kernel-candidate/stock/recovery-factory.img`
    **sha256 `956417584d2deb409761316f262732859e356a15cb5fe85436df3d5f141c5548`**（100,663,296 B，
    与设备备份 `outputs/flash-readiness/backup/recovery.live.img`、固件包 `images/recovery.img` 逐字节一致）
  - boot 备选镜像：`outputs/kernel-h7-port/kernel-candidate/boot-candidate.img`
    sha256 `4d6bc4c5a71ce98670eaa9c7b13cc4cf3c96ca3a2739a023222be5264c2077c1`
- `fastboot boot`（RAM 启动）**不可用**（原厂镜像也会被拒，见 §3），因此验证内核必须写分区：
  recovery 通道优先，boot 通道作为备选。
- 本文件中所有命令**都要等 Lead 与用户确认后执行**；任何一步失败按 §6 回滚。

---

## 1. 候选内核复核（与设备运行内核的关系）

| 项 | 值 | 备注 |
|---|---|---|
| 来源 | `/var/tmp/matepad11-kernel4-kgapbuild`（DBY 4.0 4.19.157 源码 + 补丁 0001–0006） | 构建脚本：`kernel-candidate/scripts/16_build_candidate_kernel.sh` |
| `Image.gz` | 22,239,120 B，sha256 `dd90233dda66c87d3d8f3cc6f886d912ed706139571652cd56a979b1a291a00f` | gzip magic `1f8b`，解压后 57,415,696 B，ARM64 Image magic `ARMd`@0x38 |
| UTS | `4.19.157-perf+`（与设备 `uname` 一致） | vermagic 字符串：`4.19.157-perf+ SMP preempt mod_unload modversions aarch64` |
| 关键 config | `ANDROID_BINDERFS=y`、`BINDER_SENDER_INFO=y`、`CGROUP_PIDS=y`、`CGROUP_DEVICE=y`、`EROFS_FS=y`、`HW_F2FS_FS=y`、`ION=y`、`QCOM_KGSL=y`、`DRM=y`、`DMA_SHARED_BUFFER=y`、`PSI=y`、`MODULE_SIG_FORCE=n` | 与设备 config 全量 diff 共 17 项（见 `reports/config-diff-vs-device.json`） |
| 与设备 config 的差异 | 5 项为本次目标（BINDER_SENDER_INFO↑、CGROUP_PIDS↑、CGROUP_DEVICE↑、LOCALVERSION `-perf`→`-perf+`、MODULE_SIG_FORCE↓）；4 项为补丁 0005/0006 carry-over（CRYPTO_ECC/ECDSA、HMFS wiring=n）；其余为工具链派生/华为私有配置残留（CLANG_VERSION 100007→210108、CC_HAS_AUTO_VAR_INIT_ZERO、INIT_STACK_ALL_ZERO、HUAWEI_BATTERY_BENGAL_ISCD 等） | **工具链从 clang 10 换到 clang 21**，是内核能否启动的主要不确定项之一 |
| 预期新增能力 | ① `BINDER_GET_SENDER_INFO`(b/32)+feature bit2；② DRM SET/DROP_MASTER 放开 UID 3036/3041/1003；③ `msm_gem_flush_new_pages`；④ cgroup pids；⑤ cgroup devices；另 carry：`/proc/dsmm`、code-sign ECDSA、HMFS 源码接线（未启用） | System.map 已抽查：`drm_setmaster_ioctl`、`msm_gem_flush_new_pages`、`pids_css_alloc`、`devcgroup_css_alloc`、`proc_dsmm_init` 等均存在 |

---

## 2. 目标镜像结构（原厂 recovery.img vs patched recovery.img）

两者均为 Android boot header **v2、page_size 4096、100,663,296 B（96 MiB 整分区）**，镜像尾部带 **AVB footer**。

| 字段/段 | 原厂 recovery.img | patched recovery-patched-kernel.img | 校验结果 |
|---|---|---|---|
| 整镜像 | 100,663,296 B / `95641758…` | 100,663,296 B / `4c7cf2a7…` | 大小相同 |
| header magic / page / v2 | `ANDROID!` / 4096 / 2 | 相同 | ✓ |
| kernel_size | 22,254,704 | **22,239,120** | header 内仅该字段（偏移 8..11）变化 |
| kernel 段 | gzip `1f8b…` | gzip `1f8b…`，sha256 = Image.gz `dd90233d…` | ✓ gzip magic + sha 一致 |
| ramdisk_size | 519,986 | 519,986 | ✓ |
| embedded ramdisk | sha256 `a4b94ff6…` | sha256 `a4b94ff6…`（按新 header 计算的新偏移放置） | ✓ 字节一致；实际 initrd 来自 `recovery_ramdisk` 分区 |
| cmdline | 512 B | 逐字节一致 | ✓ |
| header v1/v2 扩展字段 | recovery_dtbo_size=0、dtb_size=0、dtb_addr=0 | 相同 | ✓ |
| tail（DTB 块 + 内嵌 vbmeta + AVB footer） | 位于固定偏移 22,781,952 起 | **同绝对偏移逐字节一致** | ✓（DTB magic 偏移列表完全一致：22,782,272/23,111,316/…/49,060,820） |
| AVB footer（最后 64 B） | `AVBf`，original_image_size=49,614,848，vbmeta@49,614,848，size=1344 | 同一位置、逐字节一致 | ✓（**内容为原厂签名，替换 kernel 后哈希已失效**，见 §7） |

patched 镜像的构造策略（"header 自洽的 core + 固定 tail"）：
kernel 段放在 4096 起；embedded ramdisk 按**新 kernel_size 推出的偏移**放置（保证任何按 header 解析的 bootloader 自洽）；
从原厂 tail 偏移（22,781,952）开始的 DTB/vbmeta/AVB 尾部**原样保留、绝对偏移不变**；
总长度补到整分区 100,663,296 B。这样既不会像旧脚本那样把 tail 整体前移 8 KiB（K1 历史失败的最可疑原因），
也不会把 AVB footer 移到非分区末尾位置。

构建/校验脚本：`work/kernel-gap/kernel-candidate/scripts/build_boot_candidate.py`（固定 tail 策略，内置断言，报告 `VERIFIED=true`）；
解析脚本：`parse_boot_image.py`；报告：`kernel-candidate/reports/recovery-patched-build.json`。

---

## 3. 双通道评估：内核到底能从哪里验证？

| 通道 | 能否验证候选内核 | 结论/依据 |
|---|---|---|
| `fastboot boot <img>`（RAM 启动） | ❌ **不能** | 2026-11-07 实测：自定义与**原厂** boot.img 均被 bootloader 拒绝：`Failed to load/authenticate boot image: Load Error`（`outputs/flash-readiness/ramboot-k0-test.log`、`ramboot-stock-control.log`）。此设备 ABL 不支持/禁用 ramboot。 |
| 只刷 `recovery_ramdisk`（现有 H7 迭代通道） | ❌ **不能** | recovery 的 kernel 来自 `recovery.img` 分区，`recovery_ramdisk` 只是 initrd。当前 H7 测试全部跑在原厂 recovery 内核上（这也是 kernel-gap 审计对象）。 |
| **刷 `recovery` 分区（本方案主通道）** | ✅ **能**（只需写 recovery 分区，boot 不动） | recovery.img 含 kernel；写 recovery 后 `adb reboot recovery` 即用候选内核启动。历史佐证：① K1 曾用自定义 recovery.img（含另一版内核）+ 自定义 recovery_ramdisk 实测，设备在 9 s 后进入 fastboot（说明 ABL 加载/尝试启动了它，失败点在镜像/内核而非"分区不可写"）；② header-flip 控制实验把原厂 recovery.img 改 1 处后仍能进入原厂 recovery UI（无 adb/fastboot 92 s），说明 **ABL 对 recovery 镜像的 AVB 哈希不是硬拒绝**（解锁 + vbmeta flags=3 环境）。风险仅在于"候选内核本身能否启动"。 |
| 刷 `boot` 分区（备选） | ✅ 能，但风险最高 | boot 是唯一正常启动路径；失败会进 fastboot/eRecovery，需要回滚。用户已授权刷 boot 做测试，但按本方案仅在 recovery 通道验证通过后再考虑。 |

**推荐顺序**：
1. **Stage R（recovery 内核通道）**：原厂 recovery_ramdisk + patched recovery.img → 验证"候选内核能被 ABL 加载并启动 recovery"；
   再换 H7 测试 ramdisk 跑既有 H7 流程，对比是否与 stock 内核一致/更好。
2. **Stage B（boot 备选通道，可选）**：boot-candidate.img → 正常启动 Android，用 adb/root 做**直接 ABI 验证**（probe 可执行、`/proc/config.gz`、`/proc/cgroups` 最直观）。
3. 两通道都通过后，才把候选内核用于后续 H7 合入路线（改成 boot 常驻内核或 keep recovery 通道迭代）。

---

## 4. Stage R：recovery 内核通道执行清单（优先，需用户/Lead 确认后执行）

**改动范围：仅 `recovery` 分区。boot / ramdisk / dtbo / recovery_ramdisk 均不改（recovery_ramdisk 按 H7 迭代需要另行选择写入，属既有授权流程）。**

### R0 前置检查（只读）

```powershell
$adb='D:\Program Files\platform-tools\adb.exe'
$fb ='D:\Program Files\platform-tools\fastboot.exe'
$s='DEVICE_SERIAL_REDACTED'

# 0.1 设备在线且已解锁（Android 内 adb + su 可用）
& $adb -s $s shell getprop sys.boot_completed          # 期望 1
& $adb -s $s shell "su --no-pty -c id"                  # 期望 uid=0

# 0.2 记录/核对当前分区哈希（boot 必须保持 678e06c9…，recovery 应为原厂 95641758…）
& $adb -s $s shell "su --no-pty -c 'sha256sum /dev/block/by-name/boot /dev/block/by-name/recovery /dev/block/by-name/recovery_ramdisk'"
# 期望：boot 678e06c999c95590cd1aaca4ff0760e75a08d671b40afe9dce23e482ad9e6163
#       recovery 956417584d2deb409761316f262732859e356a15cb5fe85436df3d5f141c5548
#       recovery_ramdisk b6fa03712bc979964f6f1a703a841a201e6116edfe80e994b280ab7b62ab2295（若当前是别的 H7 测试 ramdisk，记录其哈希）
```
前置条件：用户在场并确认执行；电量 ≥ 50%；USB 直连稳定；关闭休眠；窗口内不要拔线。
（回滚包已在设备侧：`/data/h7-bringup/rollback/recovery_ramdisk-stock.img`，以及 PC 侧 `kernel-candidate/stock/recovery-factory.img`。）

### R1 选择 recovery_ramdisk（二选一）

| 选项 | recovery_ramdisk | 目的 |
|---|---|---|
| R1-A（纯内核验证） | 原厂 `b6fa0371…` | 只验证"候选内核能启动 recovery 并显示原厂 recovery UI"；干扰最小 |
| R1-B（H7 流程验证） | 当前 H7 测试 ramdisk（如 ds71 / 最新 dsXX，其 sha256 以 Lead 构建记录为准） | 在候选内核上跑 H7 init_early/二阶段流程，直接观察 H7 依赖的内核接口行为 |

### R2 写入 patched recovery（推荐 Android 内 root dd，不依赖 fastboot）

```powershell
$img='D:\MatePad11\HarmonyOS7-DBY-W09\outputs\kernel-h7-port\kernel-candidate\recovery-patched-kernel.img'
$expect='4c7cf2a7eb6820c9f15cb01b44b5cb73033ff1f8cccc708f53ff20aa00b3160a'

# 2.1 PC 侧先自校验（期望哈希一致）
(Get-FileHash $img -Algorithm SHA256).Hash.ToLower()

# 2.2 push + 设备侧校验
& $adb -s $s push $img /data/local/tmp/recovery-patched-kernel.img
& $adb -s $s shell "su --no-pty -c 'sha256sum /data/local/tmp/recovery-patched-kernel.img'"   # 必须 = $expect

# 2.3 清 BCB（可选但推荐：避免上次 boot-recovery 命令残留导致意外进 recovery）
& $adb -s $s shell "su --no-pty -c 'dd if=/dev/zero of=/dev/block/by-name/misc bs=1024 count=1 conv=fsync; sync'"

# 2.4 写入（先 sync；写后读回校验）
& $adb -s $s shell "su --no-pty -c 'sync; dd if=/data/local/tmp/recovery-patched-kernel.img of=/dev/block/by-name/recovery bs=1048576 conv=fsync; sync; sha256sum /dev/block/by-name/recovery'"
# 读回哈希必须 = $expect；不一致立即执行 R5 回滚
```

备选写入方式（fastboot，等效）：`adb reboot bootloader` → `fastboot flash recovery $img` → `fastboot reboot`（或 `fastboot reboot recovery`）。

### R3 启动并按选项观察

```powershell
& $adb -s $s reboot recovery
```
预期时间线/判定：
- **R1-A**：20–60 s 内出现原厂 recovery UI（屏幕有 recovery 菜单/logo），判定候选内核被 ABL 接受且 recovery 用户态能跑；
  若无 adb/fastboot（与 header-flip 控制实验一致）→ 视为内核启动成功。
- **R1-B**：H7 init_early 启动 → loop/EROFS 挂载 → 二阶段 init；`/cache/h7-bringup/diag.txt`、`/data/h7-bringup/diag.txt`
  出现新一轮日志；≤150 s 自动回到 Android（H7 既有 deadman 行为）。与上一轮 stock 内核基线日志对比，重点看：
  - 二阶段 init 是否比 stock 内核走得更远（BINDER_GET_SENDER_INFO 补丁可能改变 IPC 行为）；
  - cgroup 相关（H7 挂 `/dev/memcg|/dev/pids|/dev/cpuset` 等）错误是否减少；
  - 是否有新 kernel oops/panic（候选内核工具链不同，重点排查）。
- 若 90–180 s 内设备进入 **fastboot**：视为候选内核/镜像启动失败 → 直接走 R5 回滚（fastboot 可用于刷回原厂 recovery）。

### R4 跑既有 H7 测试轮次（推荐先做一组对照）

- **对照**：stock 内核 + 同一 H7 ramdisk（已有历史数据，直接引用最近一轮日志）。
- **实验**：patched recovery + 同一 H7 ramdisk → 收集 `/cache/h7-bringup/**`、kmsg/diag、H7 二阶段日志，
  对比阶段推进与错误集合。**每个新 H7 轮次只需 adb push 更新 recovery_ramdisk，不必再动 recovery 分区**（内核对多次 H7 迭代稳定）。

### R5 回滚（测试结束立即执行，恢复原厂）

```powershell
$stock='D:\MatePad11\HarmonyOS7-DBY-W09\outputs\kernel-h7-port\kernel-candidate\stock\recovery-factory.img'
$expectStock='956417584d2deb409761316f262732859e356a15cb5fe85436df3d5f141c5548'
(Get-FileHash $stock -Algorithm SHA256).Hash.ToLower()      # 期望 = $expectStock

& $adb -s $s push $stock /data/local/tmp/recovery-factory.img
& $adb -s $s shell "su --no-pty -c 'sha256sum /data/local/tmp/recovery-factory.img'"
& $adb -s $s shell "su --no-pty -c 'sync; dd if=/data/local/tmp/recovery-factory.img of=/dev/block/by-name/recovery bs=1048576 conv=fsync; sync; sha256sum /dev/block/by-name/recovery'"
# 读回必须 = $expectStock

# 校验三件事：
& $adb -s $s shell "su --no-pty -c 'sha256sum /dev/block/by-name/boot /dev/block/by-name/recovery /dev/block/by-name/recovery_ramdisk'"
#  boot 仍为 678e06c9…（证明全程未动 boot）；recovery = 95641758…；recovery_ramdisk 恢复到测试前记录值
& $adb -s $s reboot
# 正常进入 HarmonyOS 4.3（getprop sys.boot_completed = 1）
```

若 Android 内 adb 不可用（极端情况：设备停在 fastboot）：
`fastboot flash recovery <stock>` → `fastboot reboot`；boot 分区未动，正常系统不受影响。

---

## 5. Stage B：boot 分区备选通道（仅在 Stage R 通过后考虑）

用途：boot 分区启动 **正常 HarmonyOS 4.3**（ramdisk 分区仍是原厂 Android ramdisk），从而获得 adb/root
环境做**直接 ABI 验证**（probe 可执行；`/proc/config.gz`、`/proc/cgroups`、`/uname` 直接可读）。

```powershell
$bootImg='D:\MatePad11\HarmonyOS7-DBY-W09\outputs\kernel-h7-port\kernel-candidate\boot-candidate.img'
$expectBoot='4d6bc4c5a71ce98670eaa9c7b13cc4cf3c96ca3a2739a023222be5264c2077c1'
$stockBoot='D:\MatePad11\HarmonyOS7-DBY-W09\outputs\baseline-20261107\boot.img'

# B1 备份（已有）：/data/h7-bringup/rollback/ 需要一份 boot.img；PC 侧 stock boot = 678e06c9…
# B2 写入（fastboot，boot 分区写前必须先做 B1）
& $adb -s $s reboot bootloader
& $fb -s $s flash boot $bootImg
& $fb -s $s reboot

# B3 验证（正常系统起来后，root）
& $adb -s $s shell "uname -a"                            # 期望 Linux ... 4.19.157-perf+ ... 2026 年构建时间
& $adb -s $s shell "su --no-pty -c 'zcat /proc/config.gz | grep -E \"BINDER_SENDER_INFO|CGROUP_PIDS|CGROUP_DEVICE|ANDROID_BINDERFS\"'"
& $adb -s $s shell "su --no-pty -c cat /proc/cgroups"     # 期望含 pids / devices 控制器
& $adb -s $s push kernel-candidate/tools/binder_feature_probe /data/local/tmp/
& $adb -s $s shell "chmod 755 /data/local/tmp/binder_feature_probe; /data/local/tmp/binder_feature_probe"
#   期望输出包含：
#   /proc/version: Linux version 4.19.157-perf+ ...（构建时间为本轮）
#   BINDER_VERSION ret=0 protocol=8
#   BINDER_FEATURE_SET ret=0 mask=0x…05  (bit0 tokenid + bit2 sender_info) => PATCH-0001-OK
#   /proc/cgroups pids: yes ; /proc/cgroups devices: yes
#   /dev/dri/card0: present

# B4 回滚
& $adb -s $s reboot bootloader
& $fb -s $s flash boot $stockBoot
& $fb -s $s reboot
# 再 root 校验 boot 分区 sha256 = 678e06c999c95590cd1aaca4ff0760e75a08d671b40afe9dce23e482ad9e6163
```
风险：boot 是唯一正常启动路径；写入后若启动失败，进 fastboot 刷回原厂 boot.img（PC 备份 + 设备
`/data/h7-bringup/rollback/boot-stock.img` 建议同时准备）。boot 失败不影响 recovery 通道（两个独立分区），
因此 Stage B 失败也不会丧失 H7 迭代能力。

---

## 6. 失败判定与止损

| 现象 | 判定 | 处理 |
|---|---|---|
| `adb reboot recovery` 后 20–60 s 内原厂 recovery UI 出现 | Stage R-A 成功（内核启动） | 记录；换 H7 ramdisk 做 R1-B |
| 90–180 s 内进入 fastboot | 候选镜像/内核启动失败 | `fastboot flash recovery stock/recovery-factory.img`；校验 sha256；记录 boot 哈希未变 |
| recovery 卡 logo/黑屏但无 fastboot | 内核可能已启动但用户态卡住 | 长按电源 10–15 s 强制关机→开机；再评估是否换 R1-A/回滚 |
| 回到 Android 后发现 boot 哈希变化 | 异常（本方案不应发生） | 立即用 `outputs/baseline-20261107/boot.img` 回刷 boot 并核对 678e06c9… |
| 正常系统无法启动（Stage B 写 boot 后） | 候选 boot 内核问题 | fastboot `flash boot` 原厂 boot.img → 重启；boot 回滚后恢复原系统 |
| 设备完全无 adb/fastboot（极端） | 恢复面 | 仅写过 recovery/boot 分区，不会破坏 bootloader/分区表；按既有 9008 兜底流程处理（本方案不涉及） |

**任何写入前都先确认**：PC 侧 `stock/recovery-factory.img` 的 sha256 = `95641758…`；
`outputs/baseline-20261107/boot.img` 的 sha256 = `678e06c9…`；设备当前分区哈希与备份一致。

---

## 7. 风险清单（含结构风险）

1. **AVB 签名已失效（结构风险，已评估）**：patched 镜像保留了原厂 AVB footer（末尾 64 B 逐字节一致），但 kernel 替换后
   AVB 哈希不再匹配。依赖条件：设备已解锁、主 vbmeta flags=3（verification+hashtree disabled，`outputs/flash-readiness/flash-and-recovery-analysis.md`），
   且 header-flip 实验证明"改了 recovery 镜像仍能进原厂 recovery"（`control-headerflip.log`，RESULT=none 92 s）。
   **若设备被重新上锁/重新启用验证，patched 镜像会被拒绝**——此时无法用华为私钥重签，只能放弃内核替换。
2. **候选内核自身能否启动（主要风险）**：工具链 clang 10→21、config 17 项差异；K1 历史实验（另一版内核 + 旧 compacting 重打包）
   曾在 9 s 内落到 fastboot。本方案已用"固定 tail"重建消除 tail/AVB 偏移问题，但仍需实机确认。失败可 100% 回滚（只写 recovery）。
3. **recovery 分区验证的局限**：验证的是"候选内核 + H7/recovery 用户态"的组合，不等于 boot 常驻内核在 Android 上的稳定性；
   后者需要 Stage B 或后续 boot 通道。
4. **boot 通道风险**（Stage B）：boot 唯一启动路径、vendor 模块（wlan/lcd 等 .ko）在候选内核上加载/CRC 兼容性、
   正常系统稳定性；回滚依赖 fastboot/Android root 备份。
5. **PMIC watchdog/bootfail**：H7 轮次内已了解的风险（bark 复位）。测试前保持既有 neutralise/disarm 措施；
   候选内核未新增 watchdog 驱动，行为应不变。
6. **测试窗口/电源/USB**：需要用户在场；电量 ≥50%；写入过程不要拔线；避免在写入中途断电。
7. **数据安全**：本方案不写 userdata/boot/ramdisk；recovery 分区写入不影响用户数据。
8. **版本漂移**：若 Lead 用新的 H7 ramdisk 或再次重编内核，必须重新生成/校验哈希，复用本计划的流程但更新 manifest。

---

## 8. 需授权声明

> **需用户明确授权后执行。** 用户已同意刷内核做测试；具体每次执行前由 Lead 再次向用户确认本次通道（recovery 或 boot）、
> 目标镜像 sha256 与回滚镜像 sha256。**本文件产出过程中未执行任何刷写、未重启设备。**

执行前请把下面三行填进测试记录：
```
本次通道: [ ] R（recovery，推荐）  [ ] B（boot，备选）
目标镜像: <path>  sha256=<...>
回滚镜像: <path>  sha256=<...>
```

---

## 9. 产物与复现

目录 `outputs/kernel-h7-port/kernel-candidate/`：

| 文件 | 说明 |
|---|---|
| `recovery-patched-kernel.img` | **主交付**：patched recovery（候选内核），sha256 `4c7cf2a7…` |
| `boot-candidate.img` | 备选：patched boot，sha256 `4d6bc4c5…` |
| `stock/recovery-factory.img` | **原厂整份备份**（只读、勿覆盖），sha256 `95641758…` |
| `artifacts/Image.gz`、`Image`、`System.map`、`kernel.config`、`utsrelease.h` | 候选内核构建产物 |
| `patches/0001..0006*.patch` | 内核补丁（0001–0003 为本轮 P0，0004/0005 carry，0006 HMFS 接线未启用） |
| `tools/binder_feature_probe`（静态 aarch64，无 libc） | 设备侧 ABI 验证：binder feature bit2、/proc/cgroups、filesystems、/dev/dri |
| `reports/*.json` | config diff、patched recovery/boot 构建与校验报告（`VERIFIED=true`） |
| `scripts/*` | 复现脚本（构建内核、解析镜像、构建 patched 镜像、config diff、生成 bundle） |
| `SHA256SUMS` / `manifest.json` | 全部文件哈希与通道优先级 |

复现（WSL，root，全部离线）：
```bash
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/kernel-gap/kernel-candidate/scripts
bash build_recovery_patched.sh     # 从固件原厂 recovery.img 重建 patched recovery + 校验 + 更新 manifest/SHA256SUMS
# 内核本体重编（如需改 config/补丁）：
bash ../../../../../work/lead-analysis/kernel-gap/scripts/16_build_candidate_kernel.sh
```
（内核候选构建日志：`work/lead-analysis/kernel-gap/data/candidate-kernel-build.log`，`CANDIDATE_BUILD_EXIT_CODE=0`。）

### 附：离线只读校验摘要（已全部通过）

- patched recovery：`ANDROID!` v2 / page 4096 / size 100,663,296；kernel gzip `1f8b`，kernel sha256 = Image.gz `dd90233d…`；
  embedded ramdisk sha256 = stock `a4b94ff6…`；cmdline 逐字节一致；tail（DTB+vbmeta+AVB）固定偏移逐字节一致；
  AVB footer 逐字节一致；总长 = 原分区大小。见 `reports/recovery-patched-build.json`（`VERIFIED=true`）。
- patched boot：同策略，sha256 `4d6bc4c5…`，报告 `reports/boot-candidate-build.json`（`VERIFIED=true`）。
- 原厂 recovery：固件包 `images/recovery.img` == 设备备份 `recovery.live.img` == bundle `stock/recovery-factory.img`，sha256 `95641758…`。
