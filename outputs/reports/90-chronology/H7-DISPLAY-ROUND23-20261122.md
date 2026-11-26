> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第二十三轮：三道上屏通道的实测结论

生成时间：2026-11-22 08:15（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND22-20261122.md](H7-DISPLAY-ROUND22-20261122.md)
本轮结论：三条候选上屏通道逐一实测——**真机厂商 VDI 不可用（缺 libgralloc_priv）、fb0 被 SELinux 拒绝、
原型 VDI 与 H7 的调用 ABI 不匹配**。其中第三条是可修的具体问题。

---

## 1. 真实厂商 VDI（2.5 MB）不可用

`work/userspace-audit/elf/vendor/lib64/libdisplay_composer_vdi_impl.z.so`（2.5 MB，822 个导出）
绑定后 HDI 接口直接变成 `iface=0`。依赖核对：

```text
libosalbase.z.so  有
libproperty.z.so  有
libgralloc_priv.z.so   ✗ 缺失（设备上也没有）
libhitrace_meter.so / libsync_fence.z.so / libipc_single.z.so / libffrt.so / libjsoncpp.z.so  有
```

即这个 VDI 不是 DBY 的（缺 Huawei gralloc），在本机无法使用。

## 2. fb0 通道被拒

```text
/dev/graphics/fb0   crw-rw---- root graphics 29:0   存在
host su 下 FB_OPEN = -13 (EACCES)                    SELinux 拒绝
lab chroot 内 FB_OPEN = -2 (ENOENT)                  runner 没有 bind /dev/graphics
```

## 3. 原型 VDI 的 ABI 不匹配（可修）

H7 的 impl 调用 VDI 的签名是：

```text
CreateLayer(uint32_t display, const LayerInfo&, uint32_t zorder, uint32_t& layerId)      4 参
SetLayerBuffer(uint32_t display, uint32_t layer, const BufferHandle*, uint32_t fenceFd,
               int32_t usage, const vector<uint32_t>& damages)                            6 参
Commit(uint32_t display, int32_t& releaseFence)
```

而原型 `composer_dby.cpp` 里导出的是 3 参 `CreateLayer(p0,p1,p2)`、4 参 `SetLayerBuffer(p0..p3)`，
于是 impl 传进来的 `&layerId` 落到了 `p2` 之外，`p2` 收到 zorder=0 → 被当成空指针 →
`CreateLayer` 直接返回 `DBY_PARAM_ERR(-1)`，后续调用自然全部失败（-4）。

**下一轮第一件事**：按上面的 4 参 / 6 参签名改 `composer_dby.cpp`（并把 `BufferHandle` 直接
取 `p2`，damages 忽略），重编后重新跑 `h7_composer_present`，看 `create_layer/set_buffer/commit`
是否变成 0。

## 4. 提交后端仍未解决

即便 ABI 修好，原型 VDI 的 `Commit` 仍走 `dby_drm_set_master()`，实测 `SET_MASTER` 返回 EINVAL。
所以修完 ABI 后，仍需要给 VDI 换一个能真正上屏的后端：

- `libcomposer` 的 `HdiDevice`（厂商 HWC）——在我们自己的进程里 `GetInstance()` 会崩，需在
  有 HWC 上下文的进程里尝试；
- 或解决 fb0 的访问（bind + SELinux 已经不允许改，风险高）。

## 5. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活。
- 实验室：`h7-dby-composer-vdi.so` / `-trace.so` 已还原为原型构建
  （SHA `ac5e8197…` / `dd47b68a…`）。
- 面板无 H7 画面，触摸未开始。