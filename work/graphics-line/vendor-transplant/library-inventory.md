# 库清单表

## A. DBY 4.3 vendor 图形库（设备只读拉取，bionic/Android）

判定列：`bionic=YES` 表示 ELF 含 `.note.android.ident`，且 NEEDED 含 Android 专有库。所有下列库 **bionic=YES**。

### A1. EGL / GLES / Vulkan
| # | 路径 | SONAME | 大小 | 主要 NEEDED | 角色 |
|---|---|---|---|---|---|
| 1 | `/vendor/lib64/egl/libEGL_adreno.so` | libEGL_adreno.so | 39,864 | libadreno_utils, libgsl, libcutils, libdl, libz, liblog, libc++/libc/libm | Adreno EGL 实现 |
| 2 | `/vendor/lib64/egl/libGLESv2_adreno.so` | libGLESv2_adreno.so | 4,128,688 | + libllvm-glnext | Adreno GLES2/3 |
| 3 | `/vendor/lib64/egl/libGLESv1_CM_adreno.so` | libGLESv1_CM_adreno.so | 233,824 | libgsl, libcutils... | GLES1 |
| 4 | `/vendor/lib64/egl/eglSubDriverAndroid.so` | eglSubDriverAndroid.so | 71,824 | libEGL_adreno, **vendor.qti.hardware.display.mapper@2/3/4**, android.hardware.graphics.mapper@2/3/4, libhidlbase, libhardware | Android EGL 与 gralloc 桥 |
| 5 | `/vendor/lib64/egl/libq3dtools_adreno.so` | libq3dtools_adreno.so | 239,856 | libgsl, libcutils... | Adreno 工具 |
| 6 | `/vendor/lib64/vulkan.adreno.so` | vulkan.adreno.so | 1,900,656 | libgsl, libllvm-glnext, QTI mapper HIDL, libnativewindow | Android Vulkan ICD |
| 7 | `/vendor/lib64/libgsl.so` | libgsl.so | 2,129,992 | libcutils, liblog, libz, libsync, libion | Adreno 内核接口（KGSL）UMD |
| 8 | `/vendor/lib64/libllvm-glnext.so` | libllvm-glnext.so | 13,907,808 | libgsl, liblog | Adreno 着色器编译器 |
| 9 | `/vendor/lib64/libadreno_utils.so` | libadreno_utils.so | 81,376 | libgsl | Adreno 公共工具 |

### A2. gralloc / mapper / allocator（Android HIDL）
| # | 路径 | SONAME | 主要 NEEDED/角色 |
|---|---|---|---|
| 10 | `/vendor/lib64/hw/gralloc.kona.so` | gralloc.kona.so | libgrallocutils/core, libqdMetaData, mapper@2/3/4, libsync — Android gralloc HAL |
| 11 | `/vendor/lib64/hw/gralloc.default.so` | gralloc.default.so | 默认 gralloc HAL |
| 12 | `/vendor/lib64/hw/android.hardware.graphics.mapper@3.0-impl-qti-display.so` | 同名 | QTI mapper@3.0 impl |
| 13 | `/vendor/lib64/hw/android.hardware.graphics.mapper@4.0-impl-qti-display.so` | 同名 | QTI mapper@4.0 impl |
| 14 | `/vendor/lib64/libgralloccore.so` | libgralloccore.so | libgrallocutils, libqdMetaData, mapper HIDL, libion |
| 15 | `/vendor/lib64/libgrallocutils.so` | libgrallocutils.so | mapper HIDL, common@1.2 |
| 16 | `/vendor/lib64/libgralloc.qti.so`、`libgralloctypes.so` | 同名 | QTI gralloc 辅助 |
| 17 | `/vendor/lib64/libqdMetaData.so` | libqdMetaData.so | QTI 元数据 |

### A3. Display composer / display engine（Android HIDL）
| # | 路径 | 角色 |
|---|---|---|
| 18 | `/vendor/lib64/vendor.qti.hardware.display.composer@1.0/2.0/3.0.so` | Android **display composer HIDL**（HWC 服务侧） |
| 19 | `/vendor/lib64/vendor.qti.hardware.display.allocator@1.0/3.0/4.0.so`、`mapper@1.0..4.0.so`、`mapperextensions@1.0/1.1.so` | Android graphics HIDL 接口 |
| 20 | `/vendor/lib64/vendor.huawei.hardware.hwdisplay@1.0..1.3.so`、`hwdisplay.displayengine@1.0/1.1/1.2.so`、`displayfactory@1.0.so` | 华为 Android 显示引擎 HIDL |
| 21 | `/vendor/lib64/hw/vendor.huawei.hardware.hwdisplay@1.1-impl.so`、`hwdisplay.displayengine@1.2-impl.so`、`hwdisplay.displayengine.algorithmproxy@1.0-impl.so`、`libhwdisplay.default.so`、`libhw_display_effect/test.so` | 显示引擎 HAL impl |
| 22 | `/vendor/lib64/libdisplayconfig.qti.so`、`libdisplaydebug.so`、`libdisplayqos.so`、`libdisplay_hdr_engine.so`、`libdisplayskuutils.so`、`libwfddisplayconfig_proprietary.so` | QTI 显示辅助库 |
| 23 | `/vendor/lib64/libdrm.so` | bionic libdrm（Android） |

### A4. DBY system 侧（bionic 框架参考）
| # | 路径 | 判定 |
|---|---|---|
| 24 | `/system/lib64/libEGL.so`、`libGLESv2.so`、`libGLESv3.so`、`libGLESv1_CM.so` | bionic=YES；Android 框架 EGL/GLES 前端（dlopen vendor `libEGL_adreno` 等） |
| 25 | `/system/lib64/libvulkan.so` | bionic=YES；Android Vulkan loader（依赖 libui/libhidlbase/libnativewindow…） |
| 26 | `/system/lib64/libgui.so`、`libui.so`、`libnativewindow.so` | bionic=YES；Android BufferQueue/Surface/ANativeWindow |
| 27 | `/system/lib64/linker64` | SONAME=`ld-android.so`（bionic linker） |
| 28 | `/system/lib64/libc.so` | `.note.android.ident`（bionic libc） |
| 29 | `/system/lib64/libcutils.so`、`liblog.so`、`libhidlbase.so`、`libhwbinder.so`、`libbinder.so`、`libhardware.so`、`libdmabufheap.so`、`libion.so`、`libsync.so`、`libm.so`、`libdl.so` | bionic=YES（Android 基础库） |

> 结论：DBY 的"图形栈"= Android/bionic EGL/GLES/Vulkan + Android HIDL gralloc/mapper/allocator/composer。**没有任何 OHOS HDF/HDF-display 或 OHOS surface ABI 的图形库。**

## B. H7 侧图形库与加载关系（musl/OHOS）

| # | 路径 | SONAME | 大小 | 角色 / NEEDED |
|---|---|---|---|---|
| 1 | `/system/lib64/libEGL.so` | libEGL.so | 370,784 | OHOS EGL 前端 wrapper：导出 `OHOS::EglWrapperLoader::LoadVendorDriver/LoadEgl_mesa/LoadGlFromMesa`；字符串 `libEGL_impl.so`、`libEGL_mesa.so`、`LoadVendorDriver Failed`、`LoadEgl_mesa Failed` |
| 2 | `/system/lib64/libGLESv3.so` | libGLESv3.so | 368,576 | GLES wrapper：`Failed to load EGL library (%s) using dlopen`、`LoadGl GLESV3 Failed` |
| 3 | `/system/lib64/libEGL_mesa.so` | libEGL_mesa.so | 260,048 | Mesa EGL 实现（musl），NEEDED `libgallium-25.0.1.so`、libsurface、libhilog、libc++/libc；导出标准 `egl*`；支持 OHOS native window、surfaceless swrast |
| 4 | `/system/lib64/libgallium-25.0.1.so` | libgallium-25.0.1.so | 15,601,656 | Mesa 25.0.1 gallium：含 swrast/softpipe 软件光栅（`DRI_SWRastLoader`、`SWRAST_NO_PRESENT`；survey4 计数 llvmpipe=0/swrast=1）与 Zink（GL-on-Vulkan） |
| 5 | `/system/lib64/libvulkan.so` | libvulkan.so | 527,032 | OHOS Vulkan loader（+ implicit layers `VkLayer_swapchain`/`iGraphics`）；vendor ICD 见下 |
| 6 | `/system/lib64/libvulkan_swapchain.so` | libvulkan_swapchain.so | 81,720 | Vulkan swapchain layer（OHOS） |
| 7 | `/system/bin/render_service` | — | 57,720 | NEEDED：librender_service.z.so、librender_service_base.z.so、libutils、libhilog、libipc_single、libc/libc++ |
| 8 | `/system/lib64/librender_service_base.z.so` | librender_service_base.z.so | 9,958,456 | NEEDED **libEGL.so、libGLESv3.so、libvulkan.so、libsurface.z.so** + 2D graphics/skia/image/color 等；含 Vulkan 后端（`RenderContextVK`、`DrawWithVulkan`） |
| 9 | `/vendor/lib64/passthrough/libmaleoon_v300.so` | **libhvgr.so** | 443,529?（`libmaleoon_v300.so`） | H7 原厂 GPU 实现（Maleoon v350）；NEEDED `libbishenggpucompiler_v350.so.15`、libsurface、libdmabufheap、libgralloc_priv、hilog、hitrace、ffrt、libc++/libc；字符串 `/dev/hvgr0`、`/dev/hisi_perf_ctrl`、`/dev/scene_ctrl`、`vendor/hisi/gpu/umd/maleoon/...` |
| 10 | `/vendor/lib64/passthrough/libEGL_impl.so`、`libGLESv1_impl.so`、`libGLESv2_impl.so`、`libGLESv3_impl.so` | → symlink 到 libmaleoon_v300.so | — | H7 EGL/GLES "vendor impl" 的默认入口（前端 dlopen 的正是这些名字） |
| 11 | `/vendor/lib64/chipsetsdk/libEGL_impl.so` 等 | → `../passthrough/...` symlink | — | 同上（chipsetsdk 视图） |
| 12 | `/vendor/lib64/libgralloc_priv.z.so` | libgralloc_priv.z.so | 26,336 | H7 gralloc 私有层（供 maleoon/hvgr 使用） |
| 13 | `/vendor/etc/vulkan/icd.d/vulkan_driver_v350.json` | — | — | H7 Vulkan ICD（Maleoon v350） |
| 14 | `/vendor/lib64/chipsetsdk/libbishenggpucompiler_v350.so.15` 等 | — | — | Maleoon 编译器（H7 vendor；体积大） |

> 说明：H7 用的是 **Huawei Maleoon v350（hvgr）**，不是 Mali；Lead 之前提的 `/dev/mali0` 应按 `/dev/hvgr0` 核对（以本表 H7 库字符串为准）。

## C. 匹配关系速查（dlopener → 被 dlopen 的实现）

| 加载者（H7） | dlopen 名称 | H7 期望的 impl ABI | DBY 对应物 | 可衔接？ |
|---|---|---|---|---|
| `/system/lib64/libEGL.so` | `libEGL_impl.so`（OHOS path：`/vendor/lib64/passthrough` 或 chipsetsdk） | OHOS EGL wrapper 内部 dispatch table（`EglWrapperDispatchTable`），impl 侧是 OHOS-musl 库（libhvgr/maleoon） | `libEGL_adreno.so`（Android bionic EGL，无 dispatch table ABI） | **否** |
| `/system/lib64/libEGL.so`（失败回退） | `libEGL_mesa.so`（系统内） | 标准 EGL C ABI + OHOS platform（OH_NativeWindow）；**H7 已自带** | — | **可用（自带）** |
| `/system/lib64/libGLESv3.so` | `libGLESv3_impl.so` / Mesa 路径 | OHOS wrapper 的 GL dispatch（`GlHookTable`）；impl = OHOS-musl | `libGLESv2_adreno.so`（Android bionic） | **否** |
| `/system/lib64/libvulkan.so` | vendor ICD json（`vulkan_driver_v350.json` → Maleoon lib） | OHOS loader 的 Vulkan ICD ABI（vulkan 标准 + OHOS 扩展） | `vulkan.adreno.so`（Android bionic ICD，依赖 Android libui/HIDL mapper） | **否** |
| HDF display composer host（`composer_host`） | `libdisplay_composer_vdi_impl.z.so`（见 task-13） | OHOS C ABI（我们已实现 DBY 版） | DBY Android HIDL composer（进程/协议完全不同） | 否（也不需要） |
| HDF allocator host（`allocator_host`） | `libdisplay_buffer_vdi_impl.z.so` | OHOS C++ `IDisplayBufferVdi`（我们已实现） | DBY Android gralloc/allocator HIDL | 否（也不需要） |
