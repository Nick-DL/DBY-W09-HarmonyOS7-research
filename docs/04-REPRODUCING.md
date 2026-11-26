# 接手、材料准备与复现

## 先建立正确预期

这是研究源代码集，尚无一键 ROM 或可直接复现全部历史设备目录的安装器。仅给出两类可复现入口：**独立离线构建**，及有前置材料清单的**逐级设备实验**。不能将 `DT_NEEDED` 静态闭包当作动态插件、资源、产品配置、身份与启动环境齐备。

## 1. 自备材料与工具

- WKI-W10 `207.0.0.109(SP6)` 同版供体，优先保留 base/cust/preload 的校验信息。历史整包 SHA256 为 `6b9be1059bd4c1789c9699a3a91b0a971aa2c155f91bf310e28e315e2be7f278`，该摘要不能替代所有镜像/文件校验。
- 可提取的 system/vendor/chip_prod/sys_prod 文件系统；少数早期 recovery 阶段还挂载 cust。`work/inspect_wki_payload.py`、`read_wki_userspace.py`、`download_extract_wki.py` 保留解析/分段校验方法，网络列表和固件由使用者自行准备。
- Python 3.10+；静态 ELF 分析额外安装 `requirements-analysis.txt`；LLVM/Clang + lld；必要时 binutils、7-Zip/EROFS 工具、cpio。WSL 只作为构建环境，不是实验设备。
- 实机阶段另需自己的 DBY 基线与恢复镜像、adb/fastboot、已授权 root；不要照抄原设备序列号或旧 manifest。

## 2. 最小离线构建（推荐先完成）

```sh
python tools/prepare_donor.py --group build --root system=/private/extracted-system
python tools/prepare_donor.py --group build --root system=/private/extracted-system --apply
bash tools/build_vdi.sh
```

默认只打印计划；`--apply` 才写入本机工作树中的忽略目录。提取结果必须匹配材料清单 SHA256。支持多个 `--root PARTITION=DIR`；也可提供 `--image system=/private/system-ext4.img --sevenzip 7z`。读取 EROFS 请先用适合的 EROFS 工具导出目录，再使用 `--root`，不要假定固件 `.img` 都是 ext4。

`build_vdi.sh` 只编译自有源代码与已生成的 ABI 声明，不依赖 Samsung 仓库镜像或重新提取闭源库的反汇编。默认启用软件 VSync、trace、NO_PANEL_COMMIT。产物在 `local/build-vdi/`，不纳入 Git。

## 3. 恢复最小服务依赖

```sh
python tools/prepare_donor.py --group window --root system=/private/extracted-system --apply
python tools/prepare_donor.py --group ability --root system=/private/extracted-system --apply
python tools/prepare_donor.py --group config --root system=/private/extracted-system --root vendor=/private/extracted-vendor --apply
python tools/provision_native_roles.py --cfg-dir work/ability-service-audit-20261122/system/etc/init --output work/ability-service-audit-20261122/native_roles.inc --lab-uid 0
```

材料清单当前覆盖 libc/libc++ 构建前置、47 个窗口库、92 个 Ability 库，以及服务配置/文件上下文。它**不是完整 lab 根**。`work/ability-service-audit-20261122/prepare_ability_libraries.py` 与窗口准备方法保留进一步闭包提取；遇到动态装载失败须从同版镜像补齐，不能借用另一 ROM 的同名库。

NativeToken 启动器用供体 `GetAccessTokenId` 生成记录，参数来自原始 `d-caps`、`permission`、`permission_acls` 和 APL；`caps` 是 Linux capability，不能当作 d-caps。`--lab-uid 0` 是本轮开发实验的明确 UID 选择，不代表原生 UID/SELinux 域已经恢复。

最小 profile 也由自己的供体生成，不随本仓库分发原始 JSON：

```sh
python tools/select_foundation_profile.py --input work/ability-service-audit-20261122/system/profile/foundation.json --output work/window-service-audit-20261122/w.json --window-only
python tools/select_foundation_profile.py --input work/ability-service-audit-20261122/system/profile/foundation.json --output work/ability-service-audit-20261122/f.json
```

## 4. 实机实验应如何接续

先读工具地图，再审查选定 runner 的每一项 bind 和 `/data/local/tmp` 前置路径。历史 runner 假设原作者的根目录、临时参数服务器、已有 Binder 节点、辅助程序与此前暂存件存在；不要在空目录直接执行。

分层恢复顺序：

1. libc/loader smoke 与参数服务器；原版 SAMgr 的实验 Binder 连接与负例查询。
2. 原版 SA3503、NativeToken SDK 查询及权限正反例；原版 SA3901。
3. NativeBuffer/NativeWindow 两帧；原版 RS/4606/4607 与 no-panel compositor。
4. foundation/appspawn/Settings，优先得到真实系统页和连续缓冲。
5. 审查后的 recovery 双 plane 提交，最后实体触摸与页面变化。

每轮收集真实进程状态、库哈希、对象/缓冲元数据、退出原因和恢复核验。65s 观察上限退出 124 不等于崩溃，也不能证明长期稳定。

## 5. 主机路径和环境差异

历史源码保留了原工作目录 `D:/MatePad11/HarmonyOS7-DBY-W09` 与 `/mnt/d/...`，以便追溯当时命令。新离线工具通过自身路径定位项目，适合任意克隆目录；历史脚本需逐个调整，不应全局替换设备路径或固件产品路径。

若 Codex 受限执行环境中的 WSL 报“指定的登录会话不存在”，先在正常 Windows 会话或获准的环境外对照同一命令。本项目已验证 Ubuntu、Clang、lld 正常。另一个已遇到的问题是 Windows CRLF 导致 `/bin/sh` 的 `set: Illegal option`，应把脚本保存为 LF。

## 仍需接手者补齐的资料

没有公开原始运行根的所有提取文件/补丁产物，没有重建全部历史 `/data/local/tmp` 的自动部署器。原始日志、帧、二进制、设备账号与 Token DB 均需本地重新生成。公开摘要的哈希可用于比对来源，不能绕过这些前置条件。
