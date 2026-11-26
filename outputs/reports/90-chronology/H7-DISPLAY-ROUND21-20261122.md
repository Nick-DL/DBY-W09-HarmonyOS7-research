> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第二十一轮：找到可行的上屏入口（HdiDevice → Android HWC）

生成时间：2026-11-22 06:50（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND20-20261122.md](H7-DISPLAY-ROUND20-20261122.md)
本轮结论：确认实验室的 `libcomposer.z.so` 里就有 **DBY 厂商 composer 客户端**
`OHOS::Rosen::HdiDeviceImpl`（`CreateLayer / SetLayerBuffer / Commit / CommitAndGetReleaseFence`），
并且有 `HdiDevice::GetInstance()` 工厂。这是不依赖 DRM master、直接经 Android HWC 上屏的可行入口。

---

## 1. 为什么这条路可行

- 面板由 Android 的 `vendor.qti.hardware.display.composer-service`（PID 1194）驱动，它持有 DRM master；
- `SET_MASTER` 实测返回 EINVAL，我们无法直接 SETCRTC（上一轮结论）；
- 但 H7 的 `libcomposer.z.so` 实现了 `HdiDeviceImpl`，它本来就是 **通过厂商 HWC 接口**工作的
  ——也就是和 Android composer 同一套硬件合成通道。

## 2. 关键符号

```text
_ZN4OHOS5Rosen9HdiDevice11GetInstanceEv                                  (工厂，4 字节跳板)
_ZN4OHOS5Rosen13HdiDeviceImpl11CreateLayerEjRKNS_16GraphicLayerInfoEjRj
_ZN4OHOS5Rosen13HdiDeviceImpl14SetLayerBufferEjjRK18GraphicLayerBuffer
_ZN4OHOS5Rosen13HdiDeviceImpl6CommitEjRNS_4sptrINS_9SyncFenceEEE
_ZN4OHOS5Rosen13HdiDeviceImpl24CommitAndGetReleaseFenceEj...
```

## 3. 从反汇编推断的结构（下一轮实机验证）

`CreateLayer(displayId, info, zorder, &layerId)` 里 `GraphicLayerInfo` 的读取：

```asm
ldr d0, [x2]        ; +0x00 两个 32 位（宽/高）
ldr w8, [x2, #8]    ; +0x08 format
ldr w9, [x2, #16]   ; +0x10 另一个 32 位字段（透明度/变换一类）
```

`SetLayerBuffer(layerId, zorder, buffer)` 里 `GraphicLayerBuffer` 的读取：

```asm
ldr x8, [x3]        ; +0x00 指向 BufferHandle 的指针
ldr w8, [x21, #8]   ; 其它 32 位字段
```

## 4. 下一轮计划

1. 写探针：`HdiDevice::GetInstance()` → `CreateLayer(0, info{1600,2560,format}, 0, &layer)`；
2. buffer 用已验证可用的 buffer VDI（DRM dumb + PRIME）分配，填成纯色；
3. `SetLayerBuffer(layer, zorder, {handle})` → `Commit(0, fence)`；
4. 观察面板与 Android 侧日志；若成功，再把填充内容换成 H7 Skia（lib2d_graphics）绘制，
   这样“渲染”和“上屏”都由真实 H7 组件承担。

## 5. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活。
- 实验室：`libsurface.z.so` 已还原；各实验库已回滚。
- 面板无 H7 画面，触摸未开始。