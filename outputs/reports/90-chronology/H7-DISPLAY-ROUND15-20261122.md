> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第十五轮：事务 flush 仍未送达，考虑绕过 RS

生成时间：2026-11-22 05:00（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND14-20261122.md](H7-DISPLAY-ROUND14-20261122.md)
本轮结论：`RSUIDirector::SendMessages` 与 `RSTransactionProxy::FlushImplicitTransaction` 都调用了，
但服务端 `CreateNode` 断点（RPC thunk 与实现两处）**仍然 0 命中**。客户端的建节点命令始终没有离开进程。

---

## 1. 本轮验证

```text
STEP director=… f78=759186b780   <- SendMessages 依赖的 +0x78 字段非空（不是早退分支）
STEP txn_proxy=0x7591907380      <- RSTransactionProxy::GetInstance 成功
STEP txn_flush=done              <- FlushImplicitTransaction 已执行
```

服务端两处断点均为 0 命中：

| 断点位置 | 结果 |
|---|---|
| `RSRenderPipelineAgent::CreateNode`（`0x565ac8`，补丁库 SHA `c2aa0a15…`） | 0 |
| `RSClientToRenderConnection::CreateNode` thunk（`0x5241b4`，补丁库 SHA `cdef51ff…`） | 0 |

也就是说：`RSSurfaceNode::Create` 只在客户端建了本地对象并把命令排进某个事务队列，
但这个队列既没有被 `SendMessages`、也没有被 `RSTransactionProxy::FlushImplicitTransaction` 送出去
（或送去了别的连接）。

## 2. 两条后续路线

**A. 继续 RS 客户端**

- 检查 `RSTransactionProxy` 是否绑定了我们的 RS 连接（`SetRenderServiceClient`/`SetRSTransactionHandler` 类接口），
  以及 `RSSurfaceNode::Create` 用的是哪一个 RSContext/handler；
- 用 binder transaction log 确认客户端到底有没有向 RS 发过“事务”类请求（size 较大的 call），
  这能区分“根本没发”与“发了但服务端没处理”。

**B. 绕过 RS，直接用 H7 display composer HDI**

- 项目已有 `work/graphics-vdi/prototype/include/composer_c_abi.h`（生成的 HDI/VDI C ABI）与
  `libdisplay_composer_hdi_impl_1.5.z.so`，以及能正常工作的 composer 枚举路径（INIT/MODES）。
- 方案：自研客户端直接走 HDI（CreateLayer → SetLayerBuffer → Commit），buffer 由已修好的 buffer VDI 提供
  （DRM dumb + PRIME，lab 内实测可用）。
- 这样“渲染”仍由 H7 组件承担（H7 display composer HDI service + composer VDI），只是跳过 RS 的层管理。

## 3. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活。
- 实验室：`h7-process-screen-render-service.so` 目前是带 `brk` 的实验库；`h7-rs-connect-linked-probe`
  是带事务 flush 的自研探针（SHA `72b713f3…`）。
- 面板无 H7 画面，触摸未开始。