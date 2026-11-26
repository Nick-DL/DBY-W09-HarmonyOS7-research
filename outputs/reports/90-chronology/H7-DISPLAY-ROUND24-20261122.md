> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

> **ABI 更正：本报告的 VDI 四/六参数推断已被实际服务调用推翻。当前 CreateLayer 三参数、SetLayerBuffer 四参数，见窗口/compositor 里程碑。**

# H7 显示链路第二十四轮：VDI ABI 已按 H7 修正，但独立客户端无法驱动 composer

生成时间：2026-11-22 08:10（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND23-20261122.md](H7-DISPLAY-ROUND23-20261122.md)
本轮结论：原型 composer VDI 的 `CreateLayer/SetLayerBuffer` 已改成 H7 实际使用的 4 参/6 参签名并重新构建、
部署（这对 RS 自己的 composer 路径是实质修复）；但**独立进程里的 HDI 客户端仍然无法完成调用**——
`CreateLayer` 在到达 VDI 之前就 SIGSEGV（我们加的入口 Trace 一次都没打印）。

---

## 1. 本轮改动（已落地）

`work/graphics-vdi/prototype/src/composer_dby.cpp`：

```cpp
extern "C" int32_t CreateLayer(uint32_t display, const LayerInfo *info,
                               uint32_t zorder, uint32_t *layerId);
extern "C" int32_t SetLayerBuffer(uint32_t display, uint32_t layer,
                                  const BufferHandle *handle, uint32_t fenceFd,
                                  int32_t usage, void *damages);
```

`tools/gen_composer_abi.py` 里加了两条 override（生成器原先按 Samsung H6 bridge 的旧签名生成头文件，
会覆盖手改），现在头文件/桩文件都按 H7 的 4 参/6 参生成；`build.sh` 的 ABI 校验 **PASS**。

产物：

```text
build/libdisplay_composer_vdi_impl.z.so        SHA 6b185dee…   （无 trace）
build-trace/libdisplay_composer_vdi_impl.z.so  SHA 2e46aa94…   （带 Trace，已部署为 lab 的 -trace.so）
```

## 2. 独立客户端仍然不行

`h7_composer_present` 重跑（`h7-present-3-20261122/`）：

```text
PRESENT_START
STEP iface=0x775d086d80          接口能拿到
STEP dumb rc=0 …                 缓冲区分配/填充都正常
FILLED
CONNECT_PROBE_EXIT=139           CreateLayer 调用内崩溃
```

而 VDI 里新加的 `CREATE_LAYER_ENTER` Trace **一次都没有输出**（composer-trace.log 只有 RS 启动时的
INIT/REG_HOTPLUG/MODES 四行）。

→ 说明**独立进程里的 HDI 客户端在调用 VDI 之前就崩了**：它依赖的 composer 服务（共享内存命令队列/
HDI fd）只在 RS 进程内存在，跨进程拿不到。

## 3. 这个修复对 RS 路径仍然有意义

RS 进程内的 composer 路径是会真正调用 VDI 的（INIT/MODES 就是证据）。之前 VDI 的 3 参 `CreateLayer`
会把 impl 传入的 zorder 当成出参指针、把 layerId 当成 zorder，属于**必然失败的错位**；
现在签名对齐后，只要 RS 侧有 client buffer，layer 创建/提交就能走到我们 VDI 的 DRM 提交逻辑
（DRM 提交仍受 master 限制，需要另找后端）。

## 4. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活。
- 实验室：composer VDI 已更新为 ABI 修正版（trace 版 SHA `2e46aa94…`）。
- 面板无 H7 画面，触摸未开始。

## 5. 下一轮

1. 回到 RS 路径：确认 RS 自己的 composer 调用是否因为 ABI 修正而前进（用 trace 看是否出现
   `CREATE_LAYER_ENTER` / `LAYER_BUFFER`）；
2. 若 RS 仍不建 layer，说明 RS 侧根本没有把 client surface 提交上来（回到 buffer 申请那一步）；
3. 同时评估：既然独立进程无法驱动 composer，是否改为让 RS 直接渲染我们准备的图像
   （例如通过 `RSSurfaceNode` 的 buffer 由服务端分配）。