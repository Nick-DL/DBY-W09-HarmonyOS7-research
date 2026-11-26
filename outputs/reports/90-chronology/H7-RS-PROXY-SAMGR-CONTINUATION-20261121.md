> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 RenderService 代理与 SAMgr 交接：2026-11-21

## 结论

本轮仍未达到验收：DBY-W09 面板没有显示稳定的 H7 系统界面，也没有取得 H7 触摸改变界面的证据。设备保持原 4.3 开机，`sys.boot_completed=1`，本轮没有刷写或重启。

首帧链路的阻塞点已从“屏幕管理器为空”继续前移，并由三组独立证据收窄：

1. `RSScreenManager::ProcessScreenConnected(0)` 确实执行，且修正后的断点不再卡住 RenderService；16 秒后客户端仍得到默认/活动/主屏幕 ID 全为 `-1`。
2. 客户端 `RSRenderServiceClient::GetDefaultScreenId()` 调用 `GetRenderService()` 后得到空 `sptr` 对：对象和引用控制块均为 0。因此 `GetConnectToRenderConnection()` 根本不会成为下一层原因。
3. 客户端实际调用 `libsamgr_proxy.z.so + 0x20c38` 的非虚 `GetSystemAbility(int)` thunk；`IsOnDemandSystemAbility(10)` 返回 0。binderfs 日志进一步显示客户端 transaction 目标是 `handle 0/node 0`，并返回 `-22 (EINVAL)`，说明请求没有到达 H7 SAMgr 请求处理器。

因此当前首要故障是：**H7 客户端没有通过实验室 Binder 节点得到有效 context manager，向 handle 0 发起的 SA 查询在 Binder 层失败。**

## 已取得的实测证据

### 1. ProcessScreenConnected 断点不再阻塞服务

现行追踪器会在 `brk` 后恢复原 AArch64 指令、单步一次并继续，避免直接卡在函数入口。最后一次有效轮次同时满足：

- SA 10 已插入；
- `ProcessScreenConnected` 在 `x1=0` 命中；
- RenderService 在客户端之后仍存活；
- DBY composer 记录 `1600×2560@60`、热插拔注册和 modes；
- 客户端仍报告 `screenId=active=main=-1`、所有 screen ID 为空、connect token 为空。

日志：

- ProcessScreenConnected 有效轮 RenderService（本地材料：`outputs/reports/H7-PROCESS-STEP-ALIVE-DEVICE-20261121.log`；公开包未收录）
- 同轮客户端（本地材料：`outputs/reports/H7-PROCESS-STEP-ALIVE-CLIENT-DEVICE-20261121.log`；公开包未收录）

关键记录：

```text
TRACE breakpoint pc=...40c8 w0=... x1=0 ...
TRACE breakpoint field48=0
TRACE breakpoint field58=ffffffffffffffff
TRACE instruction after=a9087bfdd10383ff result=0
RENDER_ALIVE_AFTER_SA10=1
RENDER_ALIVE_AFTER_CLIENT=1
CONNECT screenId=18446744073709551615 active=18446744073709551615 main=18446744073709551615
SCREEN_IDS begin=0 end=0 cap=0 extra=0
CONNECT screen=0 token=0 0 0 0
```

`field48=0` 和 `field58=-1` 是函数入口、插入 screen 前的状态。不能据此宣称插入失败；该轮服务在断点后继续运行，但最终客户端仍看见空屏幕。

### 2. GetConnectToRenderConnection 不是首要故障

在修正追踪器之前，`GetConnectToRenderConnection` 断点从未命中。客户端先查询屏幕 ID 并得到 `-1`，所以后续 token 查询没有走到该函数。

连接断点工件：

- [生成器](../../../work/stage_render_getconnect_field_probe.py)
- 断点库（本地材料：`work/composer-probe-root/lib64/getconnect-field-librender_service.z.so`；公开包未收录）
- SHA256：`b84f9a75c7fa6b064e760de86729fafd3d6e25955ab585528959dd7d79514dde`
- 文件偏移 `0x5b81a8`，对应 VA `0x5b91a8`

### 3. 客户端 GetRenderService 返回空代理

在 `RSRenderServiceClient::GetDefaultScreenId()` 的 `GetRenderService()` 返回点，实际调用者栈上的 pair 为：

```text
TRACE breakpoint sp_field10=0
TRACE breakpoint sp_field18=0
```

这证明服务连接中心的返回对象为空，而非屏幕管理器查询错误。

工件：

- 代理返回断点库（本地材料：`work/composer-probe-root/lib64/client-proxy-probe-librender_service_base.z.so`；公开包未收录）
- SHA256：`8dd97f4b488ecdc0120f457ca0cd05e8f8f232949537b48c955d1ae0a75b0a13`

### 4. 客户端实际查询路径已确认

`RSRenderServiceConnectHub::Connect()` 的间接调用目标为：

```text
vtable[+0x20] = libsamgr_proxy.z.so + 0x20c38
```

运行地图定位：

```text
7b43320c38  7b43314000-7b43330000 r-xp 00013000 /lib64/libsamgr_proxy.z.so
```

`+0x20c38` 是 `non-virtual thunk to SystemAbilityManagerProxy::GetSystemAbility(int)`。在真实 thunk 的 `IsOnDemandSystemAbility` 返回点观察到：

```text
w0=0
```

因此 SA 10 走普通 Get 分支。实际 thunk 与此前误定位的 `+0x18b90` 同名实现不同。

证据：

- 虚调用目标与地图（本地材料：`outputs/reports/H7-CLIENT-VTABLE-TARGET-MAP-20261121.log`；公开包未收录）
- 目标断点库（本地材料：`work/composer-probe-root/lib64/client-vtarget-probe-librender_service_base.z.so`；公开包未收录）
- SHA256：`4e7ea582b7260f284305ed857aceb625dff1fdd81e63f0232f8c5106a796fe9c`

### 5. Binder transaction 在 handle 0 返回 EINVAL

binderfs 的失败交易日志保存了关键证据：

```text
call from ... to 0:0 context h7-lab-token-20261121-1 node 0 handle 0 ... ret 29189/-22
```

`29189` 对应 H7 binder 扩展错误编号；负值为 `EINVAL`。目标 `node 0` 表示没有解析到目标 context-manager 节点，因此 SAMgr 的 `OnRemoteRequest` 不会被调用。这与“SA 10 已插入但客户端仍拿不到对象”并不矛盾：服务端插入日志和客户端 Binder 目标解析属于两个层次。

证据：

- Binder 失败交易（本地材料：`outputs/reports/H7-BINDERFS-FAILED-TRANSACTIONS-20261121.log`；公开包未收录），SHA256 `de14f8a31d2237f114664de7da510c60aa32b7737a226824238164e518ebc121`
- Binder 成功交易尾部（本地材料：`outputs/reports/H7-BINDERFS-TRANSACTIONS-20261121.log`；公开包未收录），SHA256 `2214cde543a64594cfa8f041f31f77ef14bce9bc55c5df773b9a3f734d7051b1`
- 客户端 Binder 原始字段（本地材料：`outputs/reports/H7-BINDER-RAW-CONNECT-20261121.log`；公开包未收录）

使用新普通节点 `h7-lab-token-20261121-2` 的对照没有在 binderfs 日志中产生对应 transaction。这进一步支持“客户端实际未正确绑定到预期节点”，而不支持屏幕管理器或 token 对象为空。

## 恢复出的 SAMgr 符号

SAMgr 与 proxy 均带 `.gnu_debugdata`。已解压并恢复局部符号：

- `SystemAbilityManagerStub::OnRemoteRequest`：VA `0x96754`
- `GetSystemAbilityInner`：VA `0x910b8`
- `CheckSystemAbilityImmeInner`：VA `0x8ecb8`
- `CheckSystemAbilityInner`：VA `0x90d94`
- `DynamicCache::QueryResult`：`libsamgr_proxy.z.so` VA `0x2e5a4`
- `DynamicCache::CanUseCache`：`libsamgr_proxy.z.so` VA `0x2ea64`

恢复后的 mini ELF：

- SAMgr symbols（本地材料：`work/re-symbols/samgr.mini.elf`；公开包未收录）
- samgr proxy symbols（本地材料：`work/re-symbols/libsamgr_proxy.mini.elf`；公开包未收录）

`SetAbilityFuncMap()` 还给出了请求码与处理函数的静态对应。该映射可用于下一轮在 Binder 修复后快速验证实际 code。

## 追踪器修正

原追踪器把 `brk` 写入函数入口后没有恢复，导致相关线程停在入口；仅凭断点命中不能证明后续流程。本轮修正包括：

- 在 `SIGTRAP` 后恢复原 4 字节指令；
- 使用 8 字节 `PEEKTEXT/POKETEXT` 时保留相邻 4 字节，避免下一指令被清零；
- 单步后清除待交付 `SIGTRAP`；
- 多线程模式支持 `TRACECLONE`，并可延迟附着现有进程的全部 task；
- 支持根据环境变量配置断点原指令、字段读取与地图转储。

现行源码与二进制：

- [composer_syscalls.c](../../../work/composer_syscalls.c)，SHA256 `623934d3a84a5bb49532d9fd7145f2802f81408f476b7d1d522ea98d81da7752`
- composer_syscalls.new（本地材料：`work/composer_syscalls.new`；公开包未收录），SHA256 `a8089588a135191e2502c1655ecf61bcf6e2c36e34e296fd63a60680c50de868`
- [设备运行器](../../../work/run_samgr_permission_device.sh)，SHA256 `ed2c63a480098b79a520e0be6204e46639b2c006682949cca049109d2db411a9`

注意：多线程/延迟附着的最近几轮存在启动时序敏感性。有的轮次 RenderService 在 SA 10 前退出（exit 0、170 或 132），这类轮次不得作为服务失败证据。应优先采用 `SA10_READY=1`、`RENDER_ALIVE_AFTER_CLIENT=1` 且追踪器无 FAULT 的轮次。

## 新增可复现工件

| 工件 | SHA256 |
|---|---|
| `stage_render_getconnect_field_probe.py` | `03109a5e1fae3f2ecda6488eccef066df963ff466da1b2f9d18165cd8feabc1` |
| `stage_render_screen_callback_probe.py` | `fe5d18328736935408f32612b7e80fd5826f871cc68d9b608a038509affa2361` |
| `stage_client_render_proxy_probe.py` | `38e29606e1f03746aff6999edbd1f07e662bbadb269401ca60cb091e45a48670` |
| `stage_samgr_proxy_branch_probe.py` | `37b289817a40533e79e0dfecd9fedb5ac523bf9dfa89067222eba7efe7ebad1f` |
| `stage_samgr_query_probe.py` | `3e0a7d089ea026efd678526badb21064e9b31773681c80909c4545560d7a217f` |
| ProcessScreenConnected 断点库 | `645e976a0edf5de855766a1a6b5c579c03e81886a9ee7c28e655083288b3a05e` |
| client proxy 返回断点库 | `8dd97f4b488ecdc0120f457ca0cd05e8f8f232949537b48c955d1ae0a75b0a13` |
| client vtable 目标断点库 | `4e7ea582b7260f284305ed857aceb625dff1fdd81e63f0232f8c5106a796fe9c` |
| SAMgr code12 查询断点库 | `750a48e7d61ed60b61534b463e1f2a1fd9ead23a603a7fedfed3041e5c93df21` |
| proxy 普通分支等价副本 | `0c715c80f4a51a62955bc262f44f6142c06b3010a3a12b17f4b4e78a0caf93ff` |

## 下一轮优先动作

1. **先修 Binder context manager，不要再查 screen manager。**
   在 client 打开 `/dev/binder` 后、第一次 `BINDER_WRITE_READ` 前记录 fd 的设备号、inode、context 名称；同一轮在 SAMgr 侧记录其 `/proc/<pid>/fd` 对应设备号。必须证明两端是同一 binder device，而不是只比较路径。

2. **验证 `BINDER_SET_CONTEXT_MGR` 的调用和返回。**
   对 SAMgr 设置 context manager 的 ioctl 做单向断点，记录 fd、设备号和返回码。仅有 `set samgr ready ret succeed` 和 `insert SA:10` 不足以证明 context manager 已建立。

3. **继续使用 `h7-lab-token-20261121-2` 做对照。**
   若客户端仍无该 context 的 transaction，检查隔离根 `/dev/binder` 的 bind mount 目标类型和打开时序；不要创建、卸载或销毁 binderfs。

4. **修复后按以下顺序取证。**
   - 客户端 `GetRenderService()` 返回非空 pair；
   - `GetSystemAbility(10)` 到达 `OnRemoteRequest`，记录实际 code；
   - 对应 handler 返回非空 remote object；
   - `GetConnectToRenderToken(0)` 非空；
   - DBY composer 收到 `CLIENT_BUFFER/LAYER_BUFFER/PREPARE/SET_MASTER/ADDFB/PRESENT`；
   - 面板显示真实 H7 页面；
   - 实体 evdev 触摸改变页面并保留前后帧。

5. **触摸线仍未开始本轮真机验收。**
   后续应使用 H7 `multimodalinput` 的 UID/token 和 DBY evdev 手指设备，ADB 注入只能作调试，不能作为最终验收证据。

