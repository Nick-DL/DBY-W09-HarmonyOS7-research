> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

> **ABI 更正：本报告的 VDI 四/六参数推断已被实际服务调用推翻。当前 CreateLayer 三参数、SetLayerBuffer 四参数，见窗口/compositor 里程碑。**

# H7 显示链路第二十五轮：RS 从未注册 vblank —— 合成循环没有节拍

生成时间：2026-11-22 09:00（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND24-20261122.md](H7-DISPLAY-ROUND24-20261122.md)
本轮结论：在 composer VDI 的 `RegDisplayVBlankCallback` 加 Trace 后实测——**RS 一次都没有注册 vblank 回调**；
结合此前 composer trace 里从未出现 layer 相关调用，可以判断 **RS 的合成循环在本实验室里根本没有节拍**。

---

## 1. 本轮验证

在 `composer_dby.cpp` 的 `RegDisplayVBlankCallback` 入口加 `Trace("REG_VBLANK", ...)`，重建 trace 版并部署后跑完整一轮：

```text
composer-trace.log:
INIT / REG_HOTPLUG / HOTPLUG_REGISTERED / MODES      ← 只有初始化，没有 REG_VBLANK
run.out: CONNECT_PROBE_EXIT=139                      ← 探针仍在 CreateLayer 内崩溃（独立进程拿不到服务）
```

即：**RS 既没有注册 vblank 回调，也没有发起任何 layer 创建**。

## 2. 推论

H7 的 RS 渲染节拍来自 vsync（`CreateVSyncConnection` / vblank 回调）。本实验室里：

- composer VDI 的 `CreateVSyncConnection` 是返回 `-5` 的桩（未实现）；
- `RegDisplayVBlankCallback` 虽已实现，但 RS 从未调用它；
- 没有 vsync → RS 的合成线程不会被唤醒 → 不会产生 frame → 不会调用 composer 的
  `CreateLayer/SetLayerBuffer/Commit`。

这与我们观测到的所有现象一致：composer 只做初始化、RS 不建层、客户端拿不到 buffer。

## 3. 要真正上屏，还缺什么

1. **vsync 连接**：实现 `CreateVSyncConnection` 返回一个可供 RS 使用的连接对象（需要实现
   `VSyncIConnection` 的 IPC 侧），或在 VDI 侧主动按 60Hz 触发 vblank 回调并让 RS 注册；
2. **display buffer 服务**：RS 申请 buffer 时走的是 buffer HDI（`AllocMem` 从未被调用），
   需要在实验室里提供能连上的 buffer 服务端（我们的 `libdisplay_buffer_vdi_impl` 实现已就绪）；
3. 有了 1、2 之后，`CreateLayer/SetLayerBuffer/Commit` 才会被真正调用，届时 VDI 的 DRM 提交仍需解决
   master 问题（`SET_MASTER` 返回 EINVAL）。

## 4. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活。
- 实验室：composer VDI 为带 REG_VBLANK trace 的构建（trace 版）。
- 面板无 H7 画面，触摸未开始。
- 依据这三轮的同一阻塞条件（VSync/Buffer HDI 服务缺失），已连续多轮无法推进到“面板出画面”。