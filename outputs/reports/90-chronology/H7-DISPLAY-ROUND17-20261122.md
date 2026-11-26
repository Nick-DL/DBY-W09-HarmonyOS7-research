> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第十七轮：突破——服务端确实收到并处理建层请求

生成时间：2026-11-22 05:20（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND16-20261122.md](H7-DISPLAY-ROUND16-20261122.md)
本轮结论：用“函数入口改死循环”的旁证法替代失效的 tracer，证明 **客户端的建层请求确实到达服务端**，
且服务端走的入口是 `RSRenderPipelineAgent::CreateNodeAndSurface`。面板仍无画面，但链路判断被彻底纠正。

---

## 1. 方法：死循环旁证（不依赖 tracer）

把目标函数入口的 `pacibsp` 换成 `b .`（无限循环）。如果该函数被调用，服务端线程会卡死，
客户端的同步调用随之阻塞（探针超时 124）；若没被调用，一切照常（探针返回 16）。

## 2. 对照实验

| 补丁点 | 现象 | 结论 |
|---|---|---|
| `RSRenderService::Init`（0x5c2b18） | RS 起不来：`SA10_READY=0`、composer 无 INIT/MODES、超时 | **方法有效**：该函数确实执行，补丁库确实被加载 |
| `RSRenderPipelineAgent::CreateNode`（0x565ac8） | 客户端正常跑完（`frame=0`，exit 16） | 该入口**没被调用** |
| `RSRenderPipelineAgent::CreateNodeAndSurface`（0x57a9bc） | 客户端在 `STEP display_sent` 之后**卡住**，`CONNECT_PROBE_EXIT=124`，RS 存活 | **服务端确实执行了这个入口** |

即：**客户端 → 服务端的建层请求是通的**；上一轮“服务端没收到命令”是 tracer 失效导致的误判，已推翻。

## 3. 现在的真实断点

```text
客户端 RSSurfaceNode::Create -> 服务端 RSRenderPipelineAgent::CreateNodeAndSurface（已证实执行）
   -> 服务端创建 RSSurfaceRenderNode + Surface 生产者
   -> 客户端拿到 Surface（node_surface 非空）
   -> 但 RSSurfaceOhosGl 的 native window（+0x40）仍为 0
   -> RequestFrame 返回空帧
```

也就是说，剩下的问题在**客户端拿到的 Surface 里没有可用的 buffer 生产者**（或 RSSurface 没把它接进 native window），
而不是“服务端没建层”。

## 4. 下一轮

1. 用同样的死循环法确认服务端是否执行 `Surface::CreateSurfaceAsProducer`（生产者创建）；
2. 检查客户端 `node_surface` 的具体类型（是否 producer 侧 Surface / 是否有 GetBufferProducer 返回空）；
3. 若生产者确实存在于客户端对象里，改为**自己构造 RSSurfaceOhosGl**（构造函数取 `sptr<Surface>`）并
   直接用它 RequestFrame，而不是用 `ExtractRSSurface` 返回的旧对象。

## 5. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活。
- 实验室：`/data/local/tmp/h7-local-render-service.so` 目前是 `CreateNodeAndSurface` 死循环实验库，
  下轮实验前需替换。
- 面板无 H7 画面，触摸未开始。