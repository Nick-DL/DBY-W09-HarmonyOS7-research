# H7 侧 dlopen 路径对照（"H7 system 框架 + DBY vendor 实现" 是否可衔接）

## 1. H7 EGL/GLES 加载链（一手：strings/readelf，库在 `/var/tmp/w10sys/system`、`/var/tmp/w10mnt-vendor`）

```
应用/render_service
   └─ librender_service_base.z.so（NEEDED libEGL.so, libGLESv3.so, libvulkan.so, libsurface.z.so）
        ├─ libEGL.so（OHOS wrapper, musl）
        │     ├─ [1] OHOS::EglWrapperLoader::LoadVendorDriver()
        │     │        dlopen("libEGL_impl.so")   ← 搜索路径：vendor passthrough / chipsetsdk
        │     │        （H7 原厂：libEGL_impl.so → libmaleoon_v300.so，SONAME=libhvgr.so）
        │     └─ [2] OHOS::EglWrapperLoader::LoadEgl_mesa()
        │              dlopen("libEGL_mesa.so")   ← H7 自带 Mesa 25.0.1（libgallium）
        ├─ libGLESv3.so（OHOS wrapper）
        │     ├─ LoadVendorDriver：dlopen("libGLESv3_impl.so") → libmaleoon_v300.so
        │     └─ Mesa 路径：LoadGlFromMesa / 失败时 fallback
        └─ libvulkan.so（OHOS loader）
              vendor ICD: /vendor/etc/vulkan/icd.d/vulkan_driver_v350.json → Maleoon
```

### 关键字符串证据
- `/system/lib64/libEGL.so`：
  - 导出符号：`_ZN4OHOS16EglWrapperLoader16LoadVendorDriverEPNS_23EglWrapperDispatchTableE`、
    `_ZN4OHOS16EglWrapperLoader14LoadGlFromMesaEPKPKcPPFvvE`、`LoadEgl_mesa`、`LoadVendorDriver`。
  - 字符串：`libEGL_impl.so`、`libEGL_mesa.so`、`libGLESv1_impl.so`、`libGLESv2_impl.so`、`libGLESv3_impl.so`、
    `Failed to dlopen %{public}s. error: %{public}s.`、`LoadVendorDriver Failed.`、`LoadEgl_mesa Failed.`、
    `can't find eglGetProcAddress() in EGL_mesa driver library.`
- `/system/lib64/libGLESv3.so`：`Failed to load EGL library (%s) using dlopen`、`LoadGl GLESV3 Failed.`
- `/system/lib64/libEGL_mesa.so`：NEEDED `libgallium-25.0.1.so`；字符串 `OHOS`、`OH_NativeWindow_*`、
  `Falling back to surfaceless swrast without DRM.`、`GBM/DRM platform not built`。
- `/system/lib64/libgallium-25.0.1.so`：`DRI_SWRastLoader`、`SWRAST_NO_PRESENT`、
  `VK_DRIVER_ID_MESA_LLVMPIPE`、`ZINK_*`（软光栅/Zink 存在）。
- `/vendor/lib64/passthrough/libmaleoon_v300.so`（SONAME `libhvgr.so`）：`/dev/hvgr0`、
  `/dev/hisi_perf_ctrl`、`/dev/scene_ctrl`、`vendor/hisi/gpu/umd/maleoon/...`。

## 2. 把 DBY vendor 库放到 H7 路径时会发生什么

假设做最直接的"bind mount 改名替换"：

| H7 期望路径/名字 | 塞入 DBY 库 | 结果 |
|---|---|---|
| `/vendor/lib64/passthrough/libEGL_impl.so`（→ 原为 libmaleoon_v300.so） | `libEGL_adreno.so` | H7 `libEGL.so` 用 `dlsym` 找 `eglGetProcAddress` 等（OHOS wrapper 预期 impl 提供 EGL dispatch 表）；DBY 库虽导出 `eglGetDisplay` 等标准 EGL，但 NEEDED bionic `libcutils.so/liblog.so/libc.so` 在 H7 musl 环境解析失败；且 `libEGL_adreno.so` 依赖 Android gralloc/mapper HIDL 才能创建 surface → **dlopen 失败或 init 失败** |
| `/vendor/lib64/passthrough/libGLESv3_impl.so` | `libGLESv2_adreno.so` | 同上（bionic 依赖 + Android EGL/ANativeWindow 语义 + `libllvm-glnext/libgsl` 需要 Android 内核接口/库） |
| `/vendor/lib64/libGLESv2_impl.so` 等 | `libGLESv2_adreno.so` | 同上 |
| Vulkan ICD（`vulkan_driver_v350.json` 内 library_path） | `vulkan.adreno.so` | OHOS `libvulkan.so` loader 以 OHOS ABI 加载 ICD；DBY ICD 依赖 bionic `libnativewindow/libui/libhidlbase`，且 Android Vulkan WSI 与 OHOS swapchain 不兼容 → **加载/初始化失败** |
| gralloc/composer | DBY Android HIDL 服务 | H7 没有 Android HIDL servicemanager/SurfaceFlinger；H7 display 走 HDF HDI（我们的 VDI），**协议不同，无法衔接** |

**根本原因（三条同时成立）**：
1. **libc ABI**：DBY 库 `note.android.ident=YES`，NEEDED bionic `libc.so/liblog.so/libcutils.so`；H7 是 musl（`libc.so` 同名但 ABI/符号不同）。
2. **加载器模型**：H7 EGL/GLES 前端有自己的 wrapper dispatch（`EglWrapperDispatchTable`/`GlHookTable`），impl 需要按 OHOS wrapper 约定导出；Android vendor 库不是这个 ABI。
3. **平台对象模型**：Android 用 ANativeWindow/AHardwareBuffer/gralloc HIDL；H7 用 OHOS surface/native window + HDF display HDI + dma-buf heap。

## 3. 可以衔接的"替代实现"（不是 DBY vendor 库）

| H7 缺口 | 可替换实现 | 来源 | 备注 |
|---|---|---|---|
| EGL/GLES backend（`libEGL_impl.so`/`libGLESv3_impl.so`） | H7 自带 `libEGL_mesa.so` + `libgallium-25.0.1.so`（软件 llvmpipe/swrast、Zink） | H7 system | 推荐先验证：屏蔽 maleoon impl → 前端 fallback Mesa |
| 未来 GPU 加速 | Mesa/freedreno（KGSL）musl 版，替换 `libEGL_mesa.so`/`libgallium` 或提供兼容 `libEGL_impl.so` | 开源 Mesa（参考项目 hmos2sweet/Samsung 的 freedreno 经验） | 需要 DBY 内核 KGSL + a6xx 固件；与 DBY Android 库无关 |
| display composer/buffer | 我们 task-13 的 DBY VDI（`libdisplay_composer_vdi_impl.z.so`、`libdisplay_buffer_vdi_impl.z.so`） | 本团队 | 与 EGL/GLES 解耦；先保证"能上屏" |
| Vulkan | H7 loader + 可选软件 Vulkan（lavapipe，若 H7 提供的 libvulkan 可加载）或后续 freedreno turnip | H7/开源 | 首 UI 不需要 Vulkan；render_service 有 GLES 路径 |

## 4. 若一定要实验"DBY vendor 二进制在 H7 进程内"（不推荐，仅记录）

唯一理论上可能的是 **bionic compat sidecar**：单独进程用 DBY 的 `linker64`+bionic libc 加载 Adreno EGL/GLES，通过共享内存/dma-buf 与 H7 通信。代价：
- 需要 bionic 运行环境（linker64、libc、liblog、libutils、libhidlbase、HIDL servicemanager）；
- 需要 Android gralloc/mapper/composer 服务（SurfaceFlinger 或自写 HIDL 客户端）；
- 跨进程 surface/fence 桥 + SELinux/namespace；
- H7 render_service 需要标准 EGL/GLES 调用 → 无法直接把 sidecar 当 EGL 用（需要一个 musl 侧 EGL 转发层 + IPC）。
工程量远超"给 DBY 写一个 VDI + Mesa/freedreno"，**不建议**。

## 5. 判定结论

- **A（直接复用 DBY vendor 库）：不可行**。
- **B1（H7 Mesa 软件兜底 + 我们的 display VDI）：可行，先做**。
- **B2（Mesa/freedreno KGSL 的 musl 构建）：后续 GPU 加速方向**。
