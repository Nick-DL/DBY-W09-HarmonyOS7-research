> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第十四轮：服务端没收到建节点命令

生成时间：2026-11-22 04:20（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND13-20261122.md](H7-DISPLAY-ROUND13-20261122.md)
本轮结论：在服务端 `RSRenderPipelineAgent::CreateNode` 下断点，**一次都没命中** ——
客户端的建节点命令根本没有到达服务端。缺的是**隐式事务的 flush**。

---

## 1. 本轮做法

1. 找到服务端处理入口：
   - `RSClientToRenderConnection::CreateNode` thunk：`0x5241b4`（转发到下面这个）
   - `RSRenderPipelineAgent::CreateNode(RSSurfaceRenderNodeConfig const&, bool)`：`0x565ac8`（入口 `pacibsp`）
2. 生成补丁库 `work/h7-render-create-node-probe.so`（`0x565ac8` 改 `brk`，SHA `c2aa0a15…`），
   部署为 `/data/local/tmp/h7-process-screen-render-service.so`（process-step 阶段的 render 库）。
3. runner 的 `process-step` 断点原指令改为 `d503237f`（`pacibsp`）。
4. 跑 `process-step`：RS 在 tracer 下启动，客户端跑我们的帧探针。

## 2. 结果

```text
SA10_READY=1  RENDER_ALIVE_AFTER_SA10=1
CONNECT_PROBE_EXIT=16            (客户端的 frame 仍为空)
RENDER_ALIVE_AFTER_CLIENT=1      RENDER_RUN_EXIT=124
服务端 tracer 日志：TRACE mt breakpoint = 0 次
```

即：客户端确实创建了 node（我们探针里 `node` 非空），但**服务端的 CreateNode 从未被调用**。
结合上一轮“RS 从未调用 AllocMem”，链条现在很清楚：

```text
客户端建节点（本地对象） -> 命令进入隐式事务 -> [没有 flush 到服务端] -> 服务端不知道有这个节点
   -> 不建 layer -> 不建 buffer 生产者 -> 客户端 producer/native window 为 0 -> RequestFrame 返回空帧
```

## 3. flush 的正确调用方式（下一轮）

- `RSUIDirector::SendMessages()` 我们已调用，但显然不足以把节点命令送出去（可能它只 flush UI director 自己的队列）。
- 候选：
  1. `RSTransactionProxy::GetInstance()` + `FlushImplicitTransaction(unsigned long, std::string const&, bool, unsigned long)`
     （空字符串用全零 24 字节即可——已知 libc++ 短字符串空值就是全零）；
  2. `RSTransaction::Commit()`：直接空参调用会崩，说明它不是静态入口，需要正确对象；
  3. 检查 `RSSurfaceNode::Create` 内部是否已经把命令放进某个 transaction handler，而该 handler 需要在
     `RSUIDirector::Create` 时用**非空 RSUIContext** 才会被 flush。

## 4. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活。
- 实验室：`h7-process-screen-render-service.so` 当前是带 `brk` 的补丁库（实验件），
  `h7-rs-connect-linked-probe` 是自研帧探针。
- 面板无 H7 画面，触摸未开始。