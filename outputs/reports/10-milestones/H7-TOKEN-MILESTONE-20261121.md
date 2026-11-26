> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 首帧链路：SA10 与 RenderService connect token 打通

生成时间：2026-11-21 23:50（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一份报告：[H7-THREE-CONVERSATION-RESEARCH-REPORT-20261121.md](../20-reviews/H7-THREE-CONVERSATION-RESEARCH-REPORT-20261121.md)
结论：**报告第 9 节第 1–3 步已跑完，并且把“客户端取得非空 RenderService token”从“未完成”推进到“已实测成立”**。仍未验收：面板上没有 H7 首帧，实体触摸还没有改变 H7 界面。

---

## 0. 一句话结论

- `0x8ed30` 的权限返回值实测为 **0**：SAMgr 的 `CheckGetSAPermission` 对全部 SA 查询都拒绝；把该分支 NOP 掉后，客户端 `GetSystemAbility(10)` 才拿到真正的 SA10 代理对象。
- 拿回代理后调用仍全部以 **4 字节错误回复**失败；根因是 RenderService 的 **接口码访问校验器**（`RSInterfaceCodeAccessVerifierBase::IsInterfaceCodeAccessAllowed` 家族）拒绝了实验进程身份。把该函数改为 `return true` 后，客户端第一次成功连上 RenderService：
  `CONNECT screenId=0`、`SCREEN_IDS` 非空、`MODE0 1600×2560@60`、`connect token=0x7209e76f80`。
- 同时解决了两个长期工具缺口：**WSL 工具链恢复可用**（能在宿主直接编译 AArch64 H7 探针），**H7 hilog 有了落盘的接包器**（`hilog_sink`），H7 组件不再“无声”。

---

## 1. 本轮实际执行的设备轮次

全部在既有 binderfs 节点 `h7-lab-token-20261121-2`（`0x1e4:6`）上完成；零刷写、零重启；宿主 `samgr`(942)、`composer`(1194) 全程存活。

| # | 阶段 | 关键输出 | 判定 |
|---|---|---|---|
| 1 | `samgr-said-step` | `0x8ed10` 处 `w0` = `1912`(0x778)、`3901`(0xf3d)、`10`(0xa) | 客户端 SA10 查询确实进入 `CheckSystemAbilityImmeInner` |
| 2 | `samgr-permissionbranch-step` | `0x8ed30` 处 26 次命中，`w0` **全为 0** | `tbz` 必然跳到 `0x8ee40` 拒绝路径 |
| 3 | `samgr-permission-nop-connect` | 客户端 68 字节 call 得到 **28:8** 回复（含 binder 对象） | 权限门是 SA10 代理空指针的直接原因 |
| 4 | 同上 + RS 校验器补丁 | `CONNECT_PROBE_EXIT=0`，`token=0x7209e76f80` | 客户端首次拿到非空 connect token |

证据目录：

- `h7-live-said-20261121/`：SA id 探针（`run.out` 内 32 条 breakpoint 记录）。
- `h7-live-nop-connect-20261121/`：NOP 权限门轮次（客户端仍拿不到屏幕，但已收到 SA10 对象）。
- `h7-live-nop-allow-20261121/`：校验器补丁试跑（该轮 `RenderService` 退出，客户端超时，保留为异常样本）。
- `h7-live-token-20261121/`：**成功轮**，含 `clean-render-permission-client.log`、`transaction-log-token.txt`、`hilog-dump.log`。

---

## 2. 权限门：实测值与结论

### 2.1 SA id 探针

`0x8ed10`（`lsr w8, w0, #0x18`）命中序列（节选）：

```text
w0=1912 x8=778
w0=3901 x8=f3d
w0=10   x8=a      <- 客户端 GetSystemAbility(10)
w0=10   x8=a      (重复多次：RSInterfaces 多处查询)
```

`w0` 与 `x8`（`w0>>24`）一致，说明探针位置与 SA id 语义正确。

### 2.2 权限分支探针

`0x8ed30`（`tbz w0,#0,0x8ee40`）单步前后共 26 次命中，`w0` **全部为 0**：

```text
TRACE mt breakpoint pc=...6d30 w0=0 ...   (×26)
```

因此此前“`w0` 未知”已闭合：**权限检查对实验身份一律拒绝**，包括 SA 10。这也解释了为什么“SAMgr 已 insert SA:10”与“客户端拿到空 sptr”可以同时成立。

### 2.3 NOP 之后的变化

`samgr-permission-nop` 把 `0x8ed30` 改成 `nop`（`1f2003d5`），`binder` 交易日志出现质变：

```text
call  from <client> to <samgr>  node 845612 handle 0 size 68:0  -> reply size 28:8
```

`28:8` 表示 28 字节数据 + 8 字节对象，即**回复里带了 binder 对象**（SA10 代理）。此前同样是 68 字节 call，回复只有 4 字节错误码。

---

## 3. 第二道门：RenderService 接口码访问校验

### 3.1 现象

拿到 SA10 代理后，客户端对 RenderService 的调用仍然失败：

```text
call  from <client> to <rs>  node ... handle 2 size 88:0 -> reply size 4:0   (×多次)
```

4 字节回复 = stub 只写了错误码，没有业务数据，因此 `GetDefaultScreenId` 返回 `-1`、`GetAllScreenIds` 为空、`GetScreenActiveMode` 全 `-1`。

### 3.2 根因

`librender_service.z.so` 中存在完整的“接口码访问校验”体系：

```text
RSInterfaceCodeSecurityManager::IsInterfaceCodeAccessible(unsigned int)
RSInterfaceCodeAccessVerifierBase::IsInterfaceCodeAccessible(unsigned int)
RSIRenderServiceInterfaceCodeAccessVerifier
RSIClientToRenderConnectionInterfaceCodeAccessVerifier
RSIClientToServiceConnectionInterfaceCodeAccessVerifier
RSRenderServiceStub::securityManager_
RSClientToRenderConnectionStub::securityManager_
RSClientToServiceConnectionStub::securityManager_
```

即每个 stub 在分发 IPC 码之前，会按调用方身份（access token / 系统进程 / 沙箱类型 / 调用次数限制）判定该接口码是否允许。实验进程是普通宿主进程 + 合成 access token，必然不满足，于是所有业务码都被拒绝。

### 3.3 补丁

补丁脚本：`work/patch_rs_access_verifier.py`

| 项 | 值 |
|---|---|
| 目标库 | `librender_service_base.z.so` |
| 函数 | `OHOS::Rosen::RSInterfaceCodeAccessVerifierBase::IsInterfaceCodeAccessible(unsigned int)` |
| VA / 文件偏移 | `0x4e02f0` / `0x4df2f0` |
| 原始字节 | `7f2303d5`（`pacibsp`） |
| 替换字节 | `20008052c0035fd6`（`mov w0,#1; ret`） |
| 产物 | `work/composer-probe-root/lib64/librender_service_base-allow.z.so` |
| 产物 SHA-256 | `00e62644dd624e70b627a5d1c5c9e55c36ebe41dbb7f058b9854a6da7c53e104` |
| 清单 | `outputs/reports/H7-RS-ACCESS-VERIFIER-PATCH.json` |

这是**私有 chroot 实验补丁**，只影响实验室根里的副本；设备上真实的 `/system/lib64` 未改动，宿主 SELinux 策略未改动。

### 3.4 补丁后的成功轮

```text
CONNECT screenId=0 active=18446744073709551615 main=18446744073709551615
SCREEN_IDS begin=0x7209e08e30 end=0x7209e08e38 cap=0x7209e08e38
MODE0 <ptr> 64000000000 3c00000a00 0        # 1600x2560@60
CONNECT screen=0 token=0x7209e76f80
EXIT_SYSCALL nr=94 status=0
```

同轮 `binder` 交易由“4 字节错误”变为真实数据（8/12/20/24 字节），且 `RenderService` 全程存活（`RENDER_ALIVE_AFTER_CLIENT=1`）。

对照验收链（上一份报告 9.6）：第 1 项（GetRenderService 非空）、第 2 项（GetSystemAbility(10) 返回非空对象）、第 3 项（connect token 非空）**已成立**；第 4–8 项（buffer/layer → composer present → 面板 → 触摸）仍未开始。

---

## 4. 工具链与可观测性

### 4.1 WSL 可用（更正交付文档）

此前交接文档写“当前无可用 WSL”，本轮实测 **WSL Ubuntu 可启动**，并具备 `clang`、`clang++`、`ld.lld`、`aarch64-linux-gnu-*`：

```text
wsl -e bash -lc "which clang clang++ ld.lld aarch64-linux-gnu-objdump"
```

已用现有脚本重编 `work/rs_connect_to_render_linked_probe` 验证链路可用。注意：PowerShell 调 `wsl` 时 `$变量` 会被 PowerShell 先展开，复杂命令应写成 `.sh` 文件再用 `bash 文件` 执行；`Set-Content -Encoding utf8` 会写 BOM，改用 `[IO.File]::WriteAllText(..., UTF8Encoding($false))`。

这条打通后，后续可以直接写新的 H7 客户端探针（建 surface、画帧、读 evdev），不必再靠二进制 patch 拼凑。

### 4.2 H7 hilog 接包器

问题：H7 组件全部走 `libhilog` → `/dev/unix/socket/hilogInput`（SOCK_DGRAM），实验室里没有 hilogd，于是每条日志都被丢弃：`HiLogAdapter_init: Can't connect to server. Errno: 111`。RenderService 因此长期“无声”。

方案：`work/hilog_sink.c` + `work/build_hilog_sink.sh`，在实验同一 netns 内绑定实验室根下的 `hilogInput/hilogOutput/hilogControl` 三个 socket，把收到的 HilogMsg 落到 `$ROOT/vendor/log/hilog-dump.log`。

实测已能读出 H7 组件日志（`SAMGR`、`PARAM`、`MUSL-LDSO`、`IPCWorkThread`、`OHOS::RS`、`RSRenderService`、`RSRenderModeConfigParser` 等 tag）。当前文本提取还比较粗糙（按可打印串切分，tag 与正文分行），后续按 `HilogMsg` 头部字段精确解析即可。

接入位置：`work/capture_live_samgr_get.sh`（先 `chroot $ROOT /hilog_sink ...`，再 exec runner）。

---

## 5. 设备与实验室当前状态

| 项 | 状态 |
|---|---|
| 设备 | DBY-W09，`4.3.0.196(C00E100)`，`boot_completed=1` |
| 宿主服务 | `samgr` 942、`composer` 1194 存活 |
| 实验室根 | `/data/local/tmp/h7-composer-wrapper-20261114` |
| SAMgr | 运行期使用 `/data/local/tmp/h7-samgr-permission-nop`（权限门 NOP） |
| RS base 库 | 已被 `librender_service_base-allow.z.so` 覆盖；原件备份 `/data/local/tmp/h7-rs-base-orig.so`（SHA `0a699e23…`） |
| 采集输出目录 | 改用 `/data/local/tmp/h7-live-capture2`；旧 `h7-live-capture` 目录出现异常只读（`EROFS`，`/proc/self/mountinfo` 无对应挂载），未强删，保留待查 |
| 遗留进程 | 无（`ps` 仅见宿主 samgr/composer） |

恢复原状：

```sh
cp /data/local/tmp/h7-rs-base-orig.so \
   /data/local/tmp/h7-composer-wrapper-20261114/lib64/librender_service_base.z.so
```

---

## 6. 下一步（按顺序）

1. **首帧**：用 WSL 编译一个真正的 H7 客户端（`RSSurfaceNode` + `Surface` 申请 buffer、写入像素、`FlushBuffer`），在 `samgr NOP + RS 校验器放行` 的实验室里跑到 DBY composer 出现 `CLIENT_BUFFER/LAYER_BUFFER/PREPARE/SET_MASTER/ADDFB/PRESENT`。
2. **上屏**：确认 DBY composer/KMS 真的把 H7 buffer 提交到面板，并保存真机画面（拍照/截屏需能证明是物理面板）。
3. **输入**：在 H7 侧直接读 `/dev/input/event2`（或把 SA 3101 再往前推），用实体手指触发首帧之后的状态变化，保存前后两帧。
4. **精确解析 hilog**：按 `HilogMsg` 布局解析 level/domain/pid/tag/正文，减少盲猜。
5. **异常样本**：`h7-live-nop-allow-20261121` 里 RenderService 以 0 退出、客户端卡在重复 code 12 的那一轮，需用 hilog 复核是否与校验器补丁的时序有关（该轮之后未复现）。

---

## 7. 证据哈希

| 文件 | SHA-256 |
|---|---|
| `work/hilog_sink` | `1f8cd79c1504dc399029a44430eb0645f6c25d17a42c168d2fcb88f6f263f2c7` |
| `librender_service_base-allow.z.so` | `00e62644dd624e70b627a5d1c5c9e55c36ebe41dbb7f058b9854a6da7c53e104` |
| `samgr-said-entry-probe` | `652eee4975f436a239fc0375c14d4510e3d046266580af5c38b7e99e0c897853` |
| `samgr-permissionbranch-entry-probe` | `0c0c5b957417b004c805d53021bcee2ef21090ecb6cd8f44d8e054551a349665` |
| `samgr-permission-nop` | `90dd9f059912085ba9f14ad3313dd4c6dd211a8f2f25ea9c1e38a5cc00dd3881` |
| runner | `b3d8774d9a7815f39d446a1fc54506a75456fcc2fb421bba3962ef166d83d73e` |

---

*本轮所有设备操作均在同一开机周期内完成，未刷写、未重启、未创建/卸载 binderfs、未修改宿主 SELinux；两处补丁均为私有 chroot 内实验补丁。*