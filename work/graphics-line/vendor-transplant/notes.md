# G1: DBY 4.3 Adreno vendor 图形栈复用可行性 — 结论与证据

- 任务：task-18，revision 2
- 日期：2026-11-08
- 设备：DBY-W09 `DEVICE_SERIAL_REDACTED`（当前运行 HarmonyOS 4.3，Android 12/SDK31，`ro.build.flavor=ohosqssi-user`，`ro.hardware.egl=adreno`、`ro.hardware.vulkan=adreno`）
- 操作：**只读** —— `adb shell ls/pull`（shell 权限，设备 user build 无法 `adb root`）；**未写设备分区、未重启**。另用本机 4.3 固件 `super.img` 等做离线核对（未写入设备）。
- 产出：本文件 + `library-inventory.md` + `h7-dlopen-map.md` + `replacement-plan.md` + `device-validation.md` + `device-pull/`（拉取的 DBY 库与设备 prop/目录清单）+ `raw/`（证据汇总）+ `tools/`（可复跑脚本）

## 0. 一句话结论

**DBY 4.3 vendor 的 Adreno 图形库不能直接复用进 H7（HarmonyOS 7）system 框架：它们是 Android/bionic（`note.android.ident`、NEEDED libcutils/liblog/libhidlbase、Android HIDL gralloc/composer/mapper）的二进制，而 H7 用户态是 musl/OHOS，H7 的 EGL/GLES "vendor impl" ABI 是 `libEGL_impl.so→libmaleoon_v300.so`（`SONAME=libhvgr.so`，依赖 `/dev/hvgr0`）。**
可行的替代路径是 **H7 自带的 Mesa 软件渲染兜底**（`libEGL_mesa.so + libgallium-25.0.1.so`，含 llvmpipe/swrast/Zink），配合我们已在做的 DBY display VDI；若需要 GPU 加速，下一步是给 DBY KGSL 构建 **freedreno/Mesa（musl）**，而不是移植 Android Adreno 库。

## 1. DBY 4.3 vendor 图形栈盘点（一手，设备拉取）

拉取位置：`device-pull/`（`vendor-egl/egl/`、`vendor-lib64-graphics/`、`vendor-hw-graphics/`、`system-lib64/`、`logs/`）。

### 1.1 EGL/GLES/Vulkan（Adreno）
| 文件 | SONAME | bionic? | 关键 NEEDED | 说明 |
|---|---|---|---|---|
| `/vendor/lib64/egl/libEGL_adreno.so` (39,864 B) | libEGL_adreno.so | **YES** | libadreno_utils/libgsl/libcutils/libdl/libz/liblog/libc++/libc/libm | Android EGL 实现 |
| `/vendor/lib64/egl/libGLESv2_adreno.so` (4.13 MB) | libGLESv2_adreno.so | **YES** | + libllvm-glnext | Android GLES2/3 实现 |
| `/vendor/lib64/egl/libGLESv1_CM_adreno.so` | libGLESv1_CM_adreno.so | **YES** | libgsl/... | GLES1 |
| `/vendor/lib64/egl/eglSubDriverAndroid.so` | eglSubDriverAndroid.so | **YES** | libEGL_adreno + **vendor.qti.hardware.display.mapper@2/3/4** + android.hardware.graphics.mapper@2/3/4 + libhardware/libhidlbase | Android EGL sub-driver，直连 **Android gralloc/mapper HIDL** |
| `/vendor/lib64/vulkan.adreno.so` | vulkan.adreno.so | **YES** | libgsl/libllvm-glnext + QTI mapper HIDL | Android Vulkan ICD |
| `/vendor/lib64/libgsl.so`、`libllvm-glnext.so`、`libadreno_utils.so` | — | **YES** | — | Adreno UMD/编译器 |

### 1.2 gralloc / allocator / composer（Android HIDL）
| 文件 | 类型 | bionic? |
|---|---|---|
| `/vendor/lib64/hw/gralloc.kona.so`、`gralloc.default.so` | Android gralloc HAL module | YES |
| `/vendor/lib64/hw/android.hardware.graphics.mapper@3.0/4.0-impl-qti-display.so` | Android mapper HIDL impl | YES |
| `/vendor/lib64/libgralloccore.so`、`libgrallocutils.so`、`libgralloc.qti.so`、`libgralloctypes.so` | QTI gralloc 库 | YES |
| `/vendor/lib64/vendor.qti.hardware.display.composer@1.0/2.0/3.0.so` | Android **display composer HIDL** | YES |
| `/vendor/lib64/vendor.qti.hardware.display.allocator@1.0/3.0/4.0.so`、`mapper@1.0..4.0.so`、`mapperextensions@1.0/1.1.so` | Android HIDL | YES |
| `/vendor/lib64/hw/vendor.huawei.hardware.hwdisplay@1.1-impl.so`、`displayengine@1.2-impl.so`、`hwdisplay.default.so` | 华为显示引擎 HIDL（Android） | YES |
| `/vendor/lib64/libdrm.so`、`libhw_display_*`、`libdisplaydebug.so` 等 | Android vendor 辅助库 | YES |

### 1.3 bionic 判定证据
- 所有拉取的 DBY 图形库都含 `.note.android.ident`（`android_ident=YES`），NEEDED 中有 Android 专有库 `libcutils.so`、`liblog.so`、`libhidlbase.so`、`libbase.so`、`libnativewindow.so`、`libvndksupport.so`、`android.hardware.graphics.*`、`vendor.qti.hardware.display.*`。
- DBY system：`system/lib64/libc.so` 含 `.note.android.ident`；`linker64` 的 SONAME = **`ld-android.so`**；`libgui.so` NEEDED `android.hardware.graphics.bufferqueue@1/2` 等 → DBY system 也是 **bionic/Android 12**（尽管 flavor 是 `ohosqssi-user`，OHOS 兼容层在 system，vendor 是 Android HIDL）。
- props：`ro.build.version.release=12`、`sdk=31`、`ro.hardware.egl=adreno`、`ro.hardware.vulkan=adreno`、`ro.gfx.driver.1=com.qualcomm.qti.gpudrivers.kona.api30`；vendor 侧 `ro.vendor.build.version.release=11`、`sdk=30`。

## 2. H7 图形栈（对照）

### 2.1 H7 的 EGL/GLES 结构
- 前端 `/system/lib64/libEGL.so`（370,784 B，musl/OHOS）导出 `OHOS::EglWrapperLoader::LoadVendorDriver` / `LoadEgl_mesa` / `LoadGlFromMesa`；字符串：
  - `LoadVendorDriver Failed.`、`LoadEgl_mesa Failed.`、`libEGL_impl.so`、`libEGL_mesa.so`、`Failed to dlopen %s`；
  - 即：EGL 前端先加载 **vendor impl**（`libEGL_impl.so`），失败则回退 **Mesa**（`libEGL_mesa.so`）。
- 前端 `/system/lib64/libGLESv3.so`：wrapper，字符串 `Failed to load EGL library (%s) using dlopen`、`LoadGl GLESV3 Failed`；同样有 vendor impl / Mesa 两条路。
- 渲染服务：`/system/bin/render_service` NEEDED `librender_service*.z.so`；`librender_service_base.z.so` NEEDED **`libEGL.so`、`libGLESv3.so`、`libvulkan.so`、`libsurface.z.so`**，并含 Vulkan 后端代码（`RenderContextVK::*`、`DrawWithVulkan`）。

### 2.2 H7 "vendor impl" 是华为 Maleoon（不是 Mali）
- `/vendor/lib64/passthrough/`：
  - `libEGL_impl.so -> libmaleoon_v300.so`、`libGLESv1/2/3_impl.so -> libmaleoon_v300.so`；
  - `libmaleoon_v300.so`：**SONAME=`libhvgr.so`**，NEEDED `libbishenggpucompiler_v350.so.15`、`libsurface.z.so`、`libdmabufheap.z.so`、`libgralloc_priv.z.so`、`libc++.so`/`libc.so`（OHOS musl）；
  - 字符串含 `/dev/hvgr0`、`/dev/hisi_perf_ctrl`、`/dev/scene_ctrl`、`vendor/hisi/gpu/umd/maleoon/...`。
- `/vendor/lib64/chipsetsdk/libEGL_impl.so` 等只是指向 `../passthrough/...` 的符号链接。
- 结论：**H7 原厂图形后端依赖 `/dev/hvgr0`（Maleoon v350）+ libmaleoon_v300.so/libhvgr.so**；DBY 没有 `/dev/hvgr0`（只有 msm/kgsl），所以 vendor 实现必然初始化失败。

### 2.3 H7 自带的 Mesa 软件渲染（关键机会）
- `/system/lib64/libgallium-25.0.1.so`（15.6 MB）：含 `DRI_SWRastLoader`、`SWRAST_NO_PRESENT`、`VK_DRIVER_ID_MESA_LLVMPIPE`（enum 字符串）、大量 `ZINK:*` → **swrast/softpipe 软件光栅 + Zink（GL on Vulkan）**；注意 `software-fallback/data/h7-graphics-survey4.txt` 计数显示 **llvmpipe=0、swrast=1**（没有编入 llvmpipe，实际软件驱动用 **softpipe/swrast**，性能很低）。
- `/system/lib64/libEGL_mesa.so`（260 KB，musl/OHOS）NEEDED `libgallium-25.0.1.so`，导出标准 `eglGetDisplay/eglInitialize/eglCreateContext/...`，字符串：
  - `OHOS` platform、`OH_NativeWindow_*`（用 OHOS native window/surface 做窗口系统）；
  - `Falling back to surfaceless swrast without DRM.`、`GBM/DRM platform not built` → 可 **surfaceless + swrast**，不依赖 DRM。
- Vulkan：H7 `libvulkan.so`（OHOS loader，527 KB）+ `/vendor/etc/vulkan/icd.d/vulkan_driver_v350.json`（Maleoon ICD）；系统层还有 `VkLayer_swapchain`、`VkLayer_iGraphics` 等 implicit layers。

## 3. 为什么"H7 system 框架 + DBY vendor 库"不能直接衔接

| 维度 | H7（musl/OHOS） | DBY 4.3 vendor（bionic/Android） | 结论 |
|---|---|---|---|
| libc/loader | musl libc、`ld-musl-aarch64.so.1`、`std::__h` | bionic libc、`ld-android.so`、`note.android.ident` | **不兼容**；dlopen 时 bionic 专有符号/`liblog`/TLS 会失败 |
| EGL 前端模型 | `libEGL.so` wrapper → dlopen `libEGL_impl.so`（OHOS ABI、Maleoon/hvgr）→ 失败回退 `libEGL_mesa.so` | Android `libEGL.so`(前端) + `libEGL_adreno.so`（vendor）；EGL 入口是 Android 标准 C ABI，但底层依赖 Android gralloc/ANativeWindow/HIDL | 即便导出名相同，**加载环境/依赖不同**；H7 wrapper 也不按 DBY 期望的方式 dlopen |
| Buffer/gralloc | OHOS display buffer HDI（HDF）+ `libdmabufheap`/dma-buf | Android gralloc HIDL（mapper@2/3/4、allocator@1/3/4）、`libgralloccore` | 两套 buffer 模型，无法互换 |
| Display composer | HDF display composer HDI（VDI 为 C ABI，见 task-13） | Android HIDL composer（`vendor.qti.hardware.display.composer@1/2/3`）+ SurfaceFlinger | 协议/进程模型不同 |
| GPU 内核接口 | 期望 `/dev/hvgr0`（Maleoon） | `/dev/kgsl-3d0`（Adreno） | H7 vendor impl 必然打不开 hvgr0 |
| Vulkan | OHOS loader + Maleoon ICD json | Android loader + `vulkan.adreno.so`（bionic ICD） | ICD 无法被 OHOS loader 加载 |

**可复用的只有"内核及以下"部分**：DBY 的 msm_drm/KGSL 内核驱动、GPU firmware、ION/dma-buf 语义（这些我们已经/正在用）。**用户态 Adreno 二进制库不可复用**。

## 4. 方案对比与推荐

| 方案 | 做法 | 可行性 | 风险/代价 | 结论 |
|---|---|---|---|---|
| A 直接复用 DBY vendor 库 | 把 `libEGL_adreno.so`/`libGLESv2_adreno.so`/gralloc/composer 改名或 bind 到 H7 vendor 路径，期望 ABI 衔接 | **不可行（0）** | bionic↔musl、HIDL↔HDF、ANativeWindow↔OHOS surface 全不匹配 | **放弃**，不要为此做设备测试 |
| A' 用 bionic sidecar 进程桥接 | 单独跑一个 Android/bionic 进程加载 Adreno EGL/gralloc，用 IPC/共享 buffer 给 H7 | 很低（1/10） | 需要 bionic runtime、Android SurfaceFlinger/gralloc HAL、跨进程 buffer/fence 桥、SELinux；工程量以周计 | 不推荐 |
| B1 **H7 Mesa 软件兜底**（推荐先做） | 让 H7 `libEGL.so/libGLESv3.so` 回退到自带 `libEGL_mesa.so + libgallium(llvmpipe/swrast)`；显示用我们的 DBY display VDI（task-13/17） | **中高（首 UI 可行）** | CPU 渲染性能低；需验证 render_service 是否接受 Mesa 路径（1-2 次实机） | **推荐第一步** |
| B2 给 DBY 构建 Mesa/freedreno（musl） | 用 Mesa 25 + freedreno/KGSL 交叉编译 `libgallium` + `libEGL_mesa.so`（或 H7 兼容 `libEGL_impl.so`），替换 H7 的 Mesa 库 | 中（需要构建/适配） | 需要 msm/kgsl Mesa 后端、OHOS surface 平台适配；周期数天~数周 | 若 B1 成功后需要 GPU 时再做 |
| C 纯软件渲染兜底 | 同 B1（H7 已内置 llvmpipe/swrast） | **中高** | 性能差但能显示首 UI | 与 B1 等价 |

## 5. 推荐路线（结合现有图形线）

1. **先做 B1 的 1 次实机验证**（见 `device-validation.md` Test 1）：在 H7 boot 镜像里**屏蔽 Maleoon vendor impl**（bind mount 空 stub 覆盖 `/vendor/lib64/passthrough/libmaleoon_v300.so` 及 4 个 symlink，或直接让 `libEGL_impl.so` 打不开），观察 render_service 是否从 `LoadVendorDriver Failed` 走到 Mesa、是否还 AP_S_PANIC。这一步不使用任何 DBY vendor 二进制。
2. 若 Test 1 通过（render_service 稳定 / 能创建 GL context），把 task-13/17 的 **DBY display composer/buffer VDI** 注入（已有方案），验证首帧 UI（Test 2）。
3. 若需要真正 GPU 加速：启动 B2（Mesa/freedreno KGSL，musl），目标替换 `/system/lib64/libEGL_mesa.so` + `libgallium-25.0.1.so`；不要碰 DBY bionic Adreno 库。
4. 若 B1 也失败（render_service 对 Mesa 路径有依赖/崩溃）：退回 task-13 的"自绘 VDI + 最小桌面"（SceneBoard 之前先显示测试图），GPU 问题单独排期。

## 6. 证据与复跑

- 设备只读拉取：`device-pull/`（含 `logs/props.txt`、`logs/vendor-lib64-ls.txt`、`logs/system-lib64-ls.txt`、拉取的库）
- 原始证据汇总：`raw/`（`final-evidence.txt`、`dby/`、`h7/` 等；部分脚本输出较大，关键行已摘入本文）
- 可复跑脚本：`tools/adb_pull.ps1`（只读拉取）、`tools/h7_chain.sh`、`tools/h7_mesa_detail.sh`、`tools/abi_compare.sh`、`tools/fw_probe.sh`
- H7 原始库位置：`/var/tmp/w10sys/system/...`、`/var/tmp/w10mnt-vendor/...`（本机 WSL，只读）

## 7. 对 Lead 的直接影响

- **不要再把时间花在"把 DBY vendor 图形库搬进 H7"上**：ABI 证据已足够判定不可行。
- render_service 复位最可能原因是 **H7 vendor EGL/GLES impl 打不开 `/dev/hvgr0`（Maleoon）**；屏蔽 vendor impl 让它走 Mesa 是一条 1 次测试即可判定、成本最低的路。
- 我们已有的 **DBY display composer/buffer VDI** 与 Mesa 软件渲染是正交的：前者解决"上屏"，后者解决"画出来"；两者组合即可先出首 UI。
- 若用户/预算允许，B2（freedreno for KGSL）是后续唯一合理的"真 GPU 加速"方向。
