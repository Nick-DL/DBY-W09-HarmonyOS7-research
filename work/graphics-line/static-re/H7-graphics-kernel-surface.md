# H7 图形栈 × DBY 4.19 内核接口面静态分析（task-20 / G3）

作者：kernel-patcher。日期：2026-11-08。范围：**纯离线静态 RE**（H7 供体二进制反汇编 + DBY 4.19 源码审计），
未碰实机，未改任何测试镜像。证据与脚本全部在本目录：`evidence/`、`asm/`、`scripts/`。
（本任务与并行的 vendor-transplant/task-18 结论互相印证：H7 原厂 GPU 后端是 **Maleoon/hvgr0**，不是 Mali/mali0；
DBY 没有 hvgr0，原厂 EGL vendor impl 必然初始化失败，H7 会回退到自带 Mesa swrast。）

## 1. H7 图形栈分层与内核接触面（实测于供体二进制）

```
render_service (57 KB) / librender_service*.z.so
 ├─ libEGL.so        (OHOS EGL wrapper)
 │    ├─ dlopen "libEGL_impl.so" → vendor/lib64/passthrough/libEGL_impl.so → libmaleoon_v300.so (SONAME=libhvgr.so)
 │    │        └── open/ioctl: /dev/hvgr0(+ /dev/hisi_perf_ctrl, /dev/scene_ctrl)   ← DBY 全部不存在
 │    └─ fallback dlopen "libEGL_mesa.so" + libgallium-25.0.1.so
 │            └── Mesa 25：swrast/softpipe + zink；构建时未链 libdrm（字符串自证），不打开 /dev/dri
 ├─ libGLESv3.so (OHOS wrapper) → libGLESv3_impl.so → 同一个 libmaleoon_v300.so
 ├─ libvulkan.so (OHOS loader) → /vendor/etc/vulkan/icd.d/vulkan_driver_v350.json → libmaleoon_v300.so
 ├─ libsurface.z.so (chipset-sdk-sp) → HDI buffer 1.4（→ allocator_host/composer_host 进程）
 ├─ libcomposer.z.so → HDI composer 客户端（IPC 到 composer_host / HDF；不直接碰 DRM）
 └─ libvsync/libe...：socketpair、sync_file fd（无直接设备节点）
```

**结论 1**：`render_service` 自身的 NEEDED 中没有 libdrm/composer VDI 直接实现；它通过
(a) EGL/GLES/Vulkan → Maleoon（hvgr0，缺失）或 Mesa（无 DRM）；
(b) HDI → composer_host/allocator_host（独立进程，经 HDF 路由到我们注入的 DBY VDI → `/dev/dri/card0`）。
因此 **render 进程直接触达的内核设备只有 binder、dma_heap（缺）、hvgr0（缺）、各种 proc/sys/memfd**。

**结论 2（纠正一个既有假设）**：H7 图形库**没有** `/dev/mali0`、`/dev/kgsl-3d0`、`/dev/ion` 的直接引用；
`/dev/mali*` 只出现在 `libmemmgrservice/librgm_manager_kits/libmemdataplugin`（性能/内存插件），
GPU 内核接口是 **`/dev/hvgr0`**（另有 `/dev/newhvgr0` 字符串，出现在 `libsquid.so`/Vulkan 驱动侧）。
ROUND35/36/37 中把 render 复位归因于 "Kirin Mali /dev/mali0" 的表述需要更正为 **Maleoon /dev/hvgr0**。

## 2. 库 → 设备节点 / ioctl → DBY 驱动对照表

| H7 库（供体路径） | 设备节点/字符串 | 提取到的 ioctl 请求（关键） | 预期驱动 | DBY 4.19 现状 |
|---|---|---|---|---|
| `vendor/lib64/passthrough/libmaleoon_v300.so`（SONAME `libhvgr.so`；也是 libEGL/GLESv1/2/3_impl 与 Vulkan ICD 的目标） | `/dev/hvgr0`、`/dev/newhvgr0`、`/dev/hisi_perf_ctrl`、`/dev/scene_ctrl`；`vendor/hisi/gpu/umd/maleoon/...` | **私有编码**：`0x40045402`、`0xc01ccc01`（dir=RW,size=28,magic=0xcc,nr=1）、`0x40505007`、`0x40087819`（magic=0x78）、`0x80044601`（magic=F,nr=1） | Huawei `hvgr` GPU 内核驱动 + perf/scene misc | **不存在**（`/proc/devices` 无 hvgr/mali/scene/perf 节点） |
| `vendor/lib64/libdisplay_composer_vdi_impl.z.so`（原厂 Kirin composer VDI；本项目镜像里通常被 DBY VDI 替换） | `/dev/dpu_cmdlist`、`/dev/gfx_builtin`、`/dev/gfx_dp`、`/dev/gfx_offline`、`/dev/graphics/dpu_res`、`/dev/graphics/fb0`、`/dev/lcd_cdm`；`/sys/class/graphics/fb0/*`、`/sys/class/gfx_*/*` | 大量 Huawei DPU 私有命令（`_IOC` magic=0x44 'D'，size 8…1080）；`FBIOGET_VSCREENINFO`(0x4600)；fb mmap | Huawei DPU 驱动 + fbdev | **DPU/gfx/lcd_cdm 不存在；`/dev/graphics/fb0` 对应 DBY msm_drm fbdev（存在）。** 若该 VDI 未被替换，H7 会按 Kirin 时序操作 DBY fb0。 |
| `vendor/lib64/passthrough/indirect/libdisplay_buffer_vdi_impl.z.so`（原厂 Kirin gralloc/allocator VDI） | `/dev/system_heap2`、`/dev/dma_heap/*`（经 libdmabufheap）、`/dev/...`；**binder** ioctl（b/1 write_read）用于 HDF IPC | DMA-HEAP `_IOWR('H',…)`；binder 事务 | dma-buf heaps（5.6+）/ Huawei system_heap2 / binder | **dma_heap 与 system_heap2 均不存在**；libdmabufheap 无 ion fallback 字符串（仅 dma_heap open+ioctl）→ 干净失败 |
| `system/lib64/chipset-sdk/libdrm.so` | `/dev/dri`、`/dev/dri/%s`、`/proc/dri/0`；标准 `drmIoctl` | 标准 DRM ioctls：`0xc0xx6400..`（drm 版本/资源/CRTC/atomic/dumb/PRIME/syncobj 等，含 0xc1/0xc2/0xcb MSM 私有区间） | DBY msm_drm（techpack display） | `/dev/dri/card0`、`renderD128` 存在；**未发现 render 链 NEEDED 或 dlopen libdrm 的强证据**（仅作为 chipset-sdk 库存在，供显示 HDF/其它组件） |
| `system/lib64/libEGL_mesa.so` + `libgallium-25.0.1.so` | 无 `/dev` 引用；字符串 `Falling back to surfaceless swrast without DRM`、`Driver bug: Built without libdrm, yet looking for HW device` | 无设备 ioctl | 纯软件（swrast/softpipe） | 可用（CPU） |
| `system/lib64/libsurface.z.so`（chipset-sdk-sp） | 无设备节点；goes → `libdisplay_buffer_hdi_impl_v1_4`（HDI IPC） | 无直接设备 ioctl | HDF allocator/composer 进程 | 取决于 VDI 注入；无非可控内核面 |
| `system/lib64/libcomposer.z.so` / `libvsync.z.so` | 无设备节点/ioctl 字符串 | — | HDF IPC / 软件 vsync | 无直接内核面 |

注：`libdisplay_buffer_vdi_impl` 的 binder ioctls 是 HDF/HDI IPC（parcel fd），不是 GPU 设备。

## 3. DBY 4.19 侧“参数/状态不匹配就可能 BUG/panic”的路径审计

| 驱动 | 审计结果（源码/配置） | 与本任务相关性 |
|---|---|---|
| `techpack/display/msm`（msm_drm/SDE） | **sde/*.c 无 BUG_ON/panic**；只有 `msm_drv.c` 4 处 `BUG_ON(!kms)`（静态、正常路径不可达）；`sde_dbg.c` 的 `panic(name)`/`panic("reset_hw")` 需 `sde_dbg_base.panic_on_err=1`（默认 `DEFAULT_PANIC=1`，kmsg 实测 panic:1）**且** `debugfs_ctrl` 中对应 bit（`DBG_CTRL_RESET_HW_PANIC`/`DBG_CTRL_PANIC_UNDERRUN`）被 debugfs 显式置位——默认 `debugfs_ctrl=0`，普通显示错误路径**不会** panic | 显示提交/UAF 类问题仍可能经其它内核 oops（panic_on_oops=1）放大；但 SDE 自身 panic 门默认关闭 |
| `drivers/gpu/msm`（KGSL/Adreno） | `BUG_ON` 少（kgsl.c:719 `BUG_ON(!kgsl_context_detached)`、sharedmem.c:599、mmu.c 注释）；ioctl 大量参数校验 `-EINVAL` | render 链**不引用 kgsl**（仅 perf/mem 插件），暂不相关 |
| `drivers/staging/android/ion` | `ion.c:96 BUG()`、`ion_heap.c:44 BUG_ON(i>=npages)`；ioctl 层有校验，但 Huawei msm_ion 私有扩展/ABI 与 H7 不保证一致 | render 链**无 libion/`/dev/ion` 引用**，低 |
| `drivers/dma-buf` | `dma-buf.c` 8 处 BUG_ON（vmap 计数/释放一致性）、`dma-fence.c` 2 处 `BUG_ON(!lock/ops)` | 用户态 mmap 不走 vmap_counter；除非 importer 泄漏 vmap，否则低 |
| `drivers/dma-buf/sync_file`、`fbdev/fbmem` | 无 BUG_ON；ioctl 参数有校验 | 低 |
| `drivers/char/adsprpc` | 无 BUG_ON；H7 图形链不引用 | 无关 |
| `kernel/panic.c` | `panic_on_oops` 由 H7 init.cfg 显式写 1（`/proc/sys/kernel/panic_on_oops 1`）→ **任何内核 oops 都会成为 AP_S_PANIC**；panic 文本不可见（loglevel=0、pstore=n） | 解释“无 panic 文本但复位”的机制 |

## 4. 关键反汇编片段（详见 `evidence/11-maleoon-ioctl-final.txt`、`asm/*.ioctl-sites.txt`）

`libmaleoon_v300.so`（GPU 用户态）的真实 ioctl 调用（`bl <ioctl@plt>` 前 12 条指令恢复出 w1 常量）：

```
407d5c: mov  w1, #0x5402
407d68: movk w1, #0x4004, lsl #16        → 0x40045402
40b350: mov  w1, #0xcc01
40b358: movk w1, #0xc01c, lsl #16        → 0xc01ccc01
6007fc: mov  w1, #0x5007
60080c: movk w1, #0x4050, lsl #16        → 0x40505007
6cd040: mov  w1, #0x7819
6cd04c: movk w1, #0x4008, lsl #16        → 0x40087819
718460: mov  w1, #0x4601
718468: movk w1, #0x8004, lsl #16        → 0x80044601
```

这些是 **Huawei 私有 ioctl 编码**（非 Linux 标准 `_IOC` 家族），只对 `hvgr` 驱动有意义。
`libdisplay_composer_vdi_impl.z.so` 的 60 个 ioctl 调用点中绝大多数是 magic=0x44('D') 的 Huawei DPU 私有命令
（如 `_IOC(dir, 0x44, nr, size)`：0x2c/772、0x13/896、0x17/8、0x24/40、0x25/36、0x33/24 等），
另有 `FBIOGET_VSCREENINFO`(0x4600)。→ 与 DBY msm_drm 无 ABI 交集。

## 5. 由此得到的静态判断

1. **当前测试镜像（ds84/ds87/ds88/ds90 等）没有伪造 `/dev/hvgr0`/`/dev/scene_ctrl`/`/dev/hisi_perf_ctrl`**：
   preinit 只 mknod `/dev/dri/card0`(226,0)、`/dev/ion`(10,62) 及原有 misc 节点。→ Maleoon GPU 路径只会**干净失败**，
   它本身不足以解释内核 panic（除非失败路径里有未发现的越界/非法 ioctl 到 fd=-1，内核返回 EBADF，不会 panic）。
2. **H7 图形链里唯一可能把“错误 ABI”施加到 DBY 真实设备上的路径**，是**原厂 Kirin composer/displayengine VDI
   未替换时打开 `/dev/graphics/fb0`**（DBY 上真实存在）以及 **render 进程内 HDF passthrough 加载我们自己的 DBY VDI
   并对 `/dev/dri/card0` 做 DRM 操作**。前者会按 Kirin 时序改写 fb var/翻页，后者走我们自研 VDI 的 dumb/PRIME 生命周期。
3. 若这两条都排除，则 **render 复位可能并非源自图形 ioctl 的内核 panic**（例如 H7 watchdog_service/关键服务逻辑、
   binder/HDF 路径或其它非图形内核路径），需要用 render 进程的 syscall trace 才能收敛。

→ 具体候选排序、排除依据与“1 次实机即可验证”的实验设计见 `panic-candidates.md`。
