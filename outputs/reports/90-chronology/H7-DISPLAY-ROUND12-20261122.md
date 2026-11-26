> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路第十二轮：buffer VDI 是可疑断点

生成时间：2026-11-22 04:20（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-DISPLAY-ROUND11-20261122.md](H7-DISPLAY-ROUND11-20261122.md)
本轮结论：排除“整库替换 libhilog 读服务端日志”的做法（会让 RenderService 崩溃）；
把怀疑点收敛到**实验室里的 buffer VDI（libdisplay_buffer_vdi_impl.z.so）**——它是 DRM dumb + PRIME 原型，
而 DRM 在 Android 运行期的可达性存疑。面板仍无画面。

---

## 1. 本轮排除项

| 尝试 | 结果 |
|---|---|
| 整库替换 `libhilog.so`（加强版：有界/可打印校验）覆盖 samgr/RS/param | **RenderService 启动即 SIGSEGV（139）**，两次均复现 → 放弃，已回滚 |
| 给探针加 `SetVisible/SetPositionZ` | `frame=0`，无变化 |
| `RSTransaction::Commit()` | SIGSEGV（不是可空参调用的入口），已回滚 |
| 直连 DRM（selftest --check） | `EACCES(-13)`；host 侧 magisk 域开不了 card0 |

## 2. 关键发现：节点 Surface 不是 ProducerSurface

```text
STEP node_surface=7702312f00 vtable=76fa8da218   -> libsurface.z.so VA 0x98218
_ZTVN4OHOS15ProducerSurfaceE = libsurface.z.so VA 0x9a208
```

两者不同，说明 `RSSurfaceNode::GetSurface()` 返回的不是 `ProducerSurface`，因此**不能**直接把
`ProducerSurface::RequestBuffer` 套在它上面（上一轮的备选路径要修正）。

## 3. 实验室 buffer VDI 现状

```text
$ROOT/vendor/lib64/libdisplay_buffer_vdi_impl.z.so   0 字节（占位）
/data/local/tmp/h7-dby-buffer-vdi.so                 72000 字节，SHA b60263f3… = 原型
                                                     （DRM dumb + PRIME 导出）
```

runner 在运行期把原型 bind 到 vendor 路径，所以 RS 看到的是原型实现。
原型 `buffer_vdi_dby.cpp` 用 `/dev/dri/card0` 的 dumb buffer + PRIME，如果 lab 内 DRM 不可用，
`CreateDisplayBufferVdi` 就会失败 → **服务端拿不到 buffer → 客户端 producer/native window 永远为空**，
这与我们观测到的 `+0x40 = 0` 完全吻合。

需要下一轮在 **lab 命名空间内**（不是 host su 上下文）验证：
- `open("/dev/dri/card0")` 是否成功（RS 日志里是 `result=16` EBUSY，说明能打开但拿不到 master）；
- `DRM_IOCTL_MODE_CREATE_DUMB` 是否成功（不需要 master，只需要 fd 与权限）。

## 4. 下一轮计划

1. 在 lab 内跑 `buffer_gpu_probe`（原型自带）或写一个小探针，直接调用 `CreateDisplayBufferVdi`，
   打印每一步的返回值，确认 buffer VDI 在 lab 内是否可用；
2. 若 dumb buffer 可用 → 问题在 RS 侧建层逻辑，继续查；
3. 若不可用 → 给 buffer VDI 换分配后端（`/dev/ion` 存在；或 KGSL），改完重编并 bind 回 lab；
4. 拿到 buffer 后再回到 `RequestFrame`。

## 5. 状态

- 设备：零刷写零重启；宿主 samgr(942)/composer(1194) 存活。
- 实验室：`h7-rs-connect-linked-probe` = 自研探针（SHA `3342bd05…`）；`libhilog.so` 为原版。
- 面板无 H7 画面，触摸未开始。