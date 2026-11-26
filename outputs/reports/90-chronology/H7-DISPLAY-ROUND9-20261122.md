> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第九轮：RSSurface 生产者链路逐层拆解

生成时间：2026-11-22 03:30（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND8-20261122.md](H7-DISPLAY-ROUND8-20261122.md)
本轮结论：把 `RequestFrame` 返回空帧的链路拆到了**渲染上下文已就绪、但 native window/buffer 阶段仍失败**。
所有关键槽位与 ABI 都已用符号核实。面板仍无画面。

---

## 1. 本轮逐层验证（`h7-frame-probe-18/19/20/21-20261122/`）

```text
STEP interfaces / token / director / ui_context
STEP display_node=7f84d93400        RSDisplayNode::Create 成功（本轮新增）
STEP display_sent                   SendMessages
STEP node / bounds / attach / send_messages
STEP surface=0x7f84c40718           ExtractRSSurface 非空
STEP slots 6..12 = ...              vtable 槽位地址
STEP vtable9=0                      此时 GetRenderContext 为空
STEP render_ctx=7f84dfd918          RenderContext::Create 成功
STEP set_render_ctx=done            SetRenderContext 已调用
STEP rc_after=7f84dfd918            再次 GetRenderContext 已非空 —— 上下文确实装进去了
STEP frame=0                        RequestFrame 仍失败（已不在这里）
```

### 关键 ABI/符号结论

| 项 | 结论 |
|---|---|
| `RSDisplayNode::Create(config&, shared_ptr<RSUIContext>)` | `(x0=config 32B, x1=&shared_ptr, x8=sret)`；config 为 `{screenId=0, 0,0,0}` |
| `RSSurface` 运行时 vptr | 指向文件内 vtable **+2 槽**；因此运行时 slot4=RequestFrame、slot5=FlushFrame |
| 运行时 slot 9 | `RSSurfaceOhos::GetRenderContext()`（返回 shared_ptr，sret） |
| `RenderContext::Create()` | 在实验室返回非空（EGL/GL 上下文可用） |
| `RSSurfaceOhos::SetRenderContext(shared_ptr)` | 调用成功，之后 GetRenderContext 非空 |

---

## 2. RequestFrame 剩余失败点

上下文已就绪后，`RequestFrame` 继续执行到：

```asm
8ce178  ldr x8, [x22, #64]   ; this->surface_（native window / buffer 句柄）
8ce180  cbz x8, 0x8ce2ec     ; 为空则走失败分支
```

`this+0x40` 这个 native window 句柄在本实验室里很可能为空——它通常由
`RSSurfaceOhos::InitSurface(...)`/节点把 Surface 生产者交给 RSSurface 时才设置。

两条后续：

1. 打印 `*(void**)(surface + 0x40)` 与 `+0x38`，确认是否为空；
2. 若为空，检查 `RSSurfaceOhos::InitSurface` 一类接口，把 `node->GetSurface()`（已非空）交给 RSSurface；
   或直接改用 `ProducerSurface::RequestBuffer/FlushBuffer`（libsurface，符号已确认）。

---

## 3. 环境

- `unshare -m` 可用、`-m -n -p` 不可用；每次成功运行后有数十秒~数分钟拒绝窗口。
- 本轮用 `work/run_lab2.ps1`（每 60s、按输出行数判定）稳定拿到 5 次有效轮次。

## 4. 状态

零刷写零重启；宿主 samgr(942)/composer(1194) 存活；设备侧探针 SHA `21b563f9…`。
面板无 H7 画面，触摸未开始。