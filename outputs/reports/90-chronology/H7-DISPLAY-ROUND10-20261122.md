> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第十轮：RequestFrame 的 native window 为空（服务端未建生产者）

生成时间：2026-11-22 04:00（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND9-20261122.md](H7-DISPLAY-ROUND9-20261122.md)
本轮结论：`RequestFrame` 的失败点锁定为 **RSSurface 的 native window 字段（+0x40）为空**，
即服务端还没有为这个 surface node 建立 buffer 生产者；用节点自带的 `Surface` 重新构造 RSSurface 也无效
（构造函数里同样拿不到生产者）。面板仍无画面。

---

## 1. 本轮实测（`h7-frame-probe-22/23-20261122/`）

```text
display_node / node / bounds / attach / send_messages   均成功
node_surface=74b7f13500        节点 Surface 非空
surface=0x74b7e40478           ExtractRSSurface 非空
vtable9=0                      GetRenderContext 初始为空
render_ctx=74b7ffd718          RenderContext 创建成功
set_render_ctx=done
fields rc=0 win=0 q=ffffffffffffffff    <-- +0x40（native window）为空
reinit_done win=0              用节点 Surface 重新构造 RSSurface，win 仍为空
frame=0
```

第二条很关键：`RSSurfaceOhosGl::RSSurfaceOhosGl(sptr<Surface> const&)`（符号已确认存在）用节点自己的
Surface 重新构造后，native window 仍然是 0 —— 说明**问题不在“没传 Surface”，而在 Surface 里也没有可用的
buffer 生产者**。

---

## 2. 代码级依据

`RSSurfaceOhosGl::RequestFrame`（base 库 `0x8ce0c4`）：

```asm
8ce178  ldr x8, [x22, #64]   ; this->nativeWindow_ (+0x40)
8ce180  cbz x8, 0x8ce2ec     ; 为空 -> 失败返回空帧
8ce184  ldr x8, [x22, #56]   ; this->renderContext_ (+0x38)
8ce188  cbz x8, 0x8ce344
...     NativeWindowHandleOpt(...) 设置几何/格式/用量
8ce238  bl RenderContextGL::MakeCurrent
```

我们已把 +0x38 的渲染上下文装好（`SetRenderContext` 后 `GetRenderContext` 非空），但 +0x40 始终为 0。

推论：**生产者在服务端**。RS 服务端只有在把该 surface node 纳入渲染树并建立 buffer 队列后，客户端才会
拿到 producer/native window。当前客户端链路（create → bounds → attach → SendMessages）在服务端没有产生
对应的 layer 创建（composer trace 里也从未出现 buffer 相关调用）。

---

## 3. 下一轮两条并行路线

**A. 继续攻 RS 客户端（首选）**

1. 用替换版 libhilog（`libhilog_trace.so`）只看客户端 dict 日志，确认 `RSSurfaceNode::Create` /
   `AttachToDisplay` 之后服务端是否创建了 `RSSurfaceRenderNode`（配合 RS 侧断点或日志）；
2. 检查是否缺少 `SetVisible(true)`、`SetBootAnimation(true)`、`SetFrameGravity` 等让节点进入合成树的设置；
3. 若服务端确实建了 layer 但 producer 仍空，检查 HDF/`dev_mgr` 缺口的实际影响点（这是项目历史阻塞）。

**B. 兜底路线（可交付“H7 渲染 + 面板显示”）**

用 H7 的 `lib2d_graphics`（Skia）离屏渲染一帧，经 H7 的 display composer HDI / DBY buffer VDI 提交到面板。
这条不依赖 RS 的 producer，项目里已有 `h7-dby-buffer-vdi.so` 与 KMS 原型基础；渲染库是真实 H7 组件，
但合成路径不如 RS 方案“系统”。

---

## 4. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活；无残留实验进程。
- 实验室：`h7-rs-connect-linked-probe` = 自研探针（SHA `a23eab2f…`）。
- 面板无 H7 画面，触摸未开始。