> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第十一轮：直连 DRM 被主控挡住，问题收敛回 RS 客户端

生成时间：2026-11-22 04:05（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND10-20261122.md](H7-DISPLAY-ROUND10-20261122.md)
本轮结论：**兜底路线（直接走 /dev/dri/card0）被现有 DRM 主控挡住**（`EACCES`），
因此上屏只能经由现有 DBY composer；RS 客户端的 buffer 生产者仍为空。面板仍无画面。

---

## 1. 兜底路线实测：直连 DRM 不可行

`work/graphics-vdi/prototype/build/dby_vdi_selftest --check`（只探测、不改显示）：

```text
[dby-vdi-selftest] start card=/dev/dri/card0 check=1
[dby-vdi-selftest] FAIL open/probe card, ret=0xfffffffffffffff3   (-13 EACCES)
```

原因：Android 的 `vendor.qti.hardware.display.composer-service`(1194) 持有 DRM master，
按约束不能杀它，所以**不能在 Android 运行期间独占 card0 上屏**。
（项目历史上 KMS 原型是在 recovery/preinit 场景跑的，和现在不同。）

结论：**唯一合规上屏路径 = 现有 DBY composer**，也就是 RS → composer HDI → DBY VDI 这条链
（composer trace 里已经能看到我们的 VDI 收到 INIT/REG_HOTPLUG/MODES）。

---

## 2. RS 客户端侧本轮试验

| 试验 | 结果 |
|---|---|
| `RSNode::SetVisible(true)` + `SetPositionZ(0)` + bounds/frame/背景色 | `frame=0`（无变化） |
| 打印 RSSurface 字段 | `+0x38=0`、`+0x40(win)=0`、`+0x48=-1` |
| 用节点 Surface 重新构造 `RSSurfaceOhosGl` | `win=0`（说明 Surface 内也没有生产者） |
| 调 `RSTransaction::Commit()` | **SIGSEGV**（该符号虽无参数，但不是可直接空参调用的静态入口），已回滚 |

---

## 3. 下一步

1. **确认服务端是否收到我们的节点命令**：RS 的 node 操作走隐式事务，`RSUIDirector::SendMessages()` 是否
   真的 flush 需要验证——用客户端 dict 日志（替换版 libhilog）看 `RSTransaction` 相关输出，或找
   `RSTransactionProxy::FlushImplicitTransaction` 的正确调用方式（成员函数，需要对象）。
2. **对服务端下断点**：在 `RSRenderServiceStub` 的 `CreateNode/CreateNodeAndSurface` 入口下断点，确认我们的
   transaction 是否到达服务端、是否真的建了 `RSSurfaceRenderNode`。
3. 若服务端确实建了 layer 但客户端拿不到 producer，检查是否缺少 HDF/`dev_mgr` 侧的 buffer 供体
   （这是项目历史阻塞，可能与 `h7-dby-buffer-vdi.so` 的实现有关）。

---

## 4. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活；无残留实验进程。
- 实验室：`h7-rs-connect-linked-probe` = 自研探针（SHA `cd8e4e74…`）。
- 面板无 H7 画面，触摸未开始。