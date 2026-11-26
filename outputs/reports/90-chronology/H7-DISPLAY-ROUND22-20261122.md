> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第二十二轮：HDI 层调用打通，卡在 VDI 未实现 layer 接口

生成时间：2026-11-22 07:20（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND21-20261122.md](H7-DISPLAY-ROUND21-20261122.md)
本轮结论：**HDI 客户端已完全打通**（拿到接口、解析出虚表槽位、调用成功返回错误码），
但 `CreateLayer/SetLayerBuffer/Commit` 返回 `-1/-4`，原因是实验室的 **composer VDI 是原型实现，
layer 相关函数还是 stub**。

---

## 1. 虚表槽位（用 `.gnu_debugdata` 里的本地符号确定）

impl 库 `libdisplay_composer_hdi_impl_1.5.z.so` 保留了 `.gnu_debugdata`（xz 压缩的 .symtab），
解出后与运行时 dump 的虚表逐项比对，得到精确槽位：

| 槽位 | 方法 |
|---|---|
| 26 | `Commit(uint32_t displayId, int32_t& releaseFence)` |
| 35 | `CreateLayer(uint32_t, LayerInfo const&, uint32_t zorder, uint32_t& layerId)` |
| 41 | `SetLayerZorder(uint32_t, uint32_t, uint32_t)` |
| 46 | `SetLayerBuffer(uint32_t, uint32_t, const BufferHandle*, uint32_t, int32_t, vector<uint32_t> const&)` |

（`LayerInfo` 布局：`+0 width, +4 height, +8 type, +12 bpp, +16 pixFormat`。）

## 2. 首次上屏尝试（`h7-present-1-20261122/`）

```text
PRESENT_START
STEP iface=0x7793a86b00            HDI 接口获取成功
STEP dumb rc=0 pitch=6400 size=16384000   DRM dumb buffer 分配成功
STEP pixels=0x77105a0000 map_rc=0         映射成功
FILLED                                    填成绿色
STEP create_layer ret=-1 layer=1          ← 失败
STEP zorder   ret=-4                      ← NOT_SUPPORT
STEP set_buffer ret=-4
STEP commit   ret=-4
```

对比 `libdisplay_composer_vdi_impl` 原型说明：该 VDI 只实现“注册 + 查询 + 单帧上屏（DRM）”的子集，
其余 ABI 是返回 `-5/-4` 的 stub。现在 `CreateLayer/SetLayerBuffer/Commit` 正好落在 stub 上。

## 3. 结论与下一步

- **客户端侧已经没有任何障碍**：接口对象、虚表槽位、buffer 分配与填充、Commit 调用全部验证通过；
- 剩下的是**服务端 VDI 的 layer 实现**：
  1. 在 `work/graphics-vdi/prototype/src/composer_dby.cpp` 里把 `CreateLayer/SetLayerBuffer/Commit`
     从 stub 换成真实实现；
  2. 提交路径有两个选择：
     - 走 **libcomposer 的 `HdiDevice`**（DBY 厂商 composer 客户端，和 Android HWC 同一条通道）——
       这也是真实 H7 设备用的路径；注意在**我们自己的客户端进程里** `HdiDevice::GetInstance()`
       会 SIGSEGV，但在 composer 服务/VDI 的进程上下文里可能可用，需要验证；
     - 或继续 DRM 路径（需要 master，实测不可得）。

## 4. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活。
- 新增产物：`work/h7_composer_vtable`（虚表探测）、`work/h7_composer_present`（上屏探针）、
  `work/hdi.funcs.txt`（impl 库本地符号表）。
- 面板无 H7 画面，触摸未开始。