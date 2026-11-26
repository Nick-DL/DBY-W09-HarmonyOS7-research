# 替换/注入方案（含 bind mount 列表、改名/stub 设计）

## 0. 结论先行

- **不实施"DBY vendor 库 → H7"的替换**（ABI 不可行，见 `notes.md`/`h7-dlopen-map.md`）。
- 实施的方案是：**屏蔽 H7 的 Maleoon vendor impl，让 H7 EGL/GLES 前端回退到自带 Mesa（软件渲染）**；显示链继续用 task-13/17 的 **DBY display composer/buffer VDI**。
- 下面给出该实验的最小 bind mount/文件清单与 stub 设计；全部通过 preinit（不改 boot-image 源码）完成。

## 1. 实验一：屏蔽 Maleoon vendor impl（触发 H7 Mesa 回退）

### 1.1 目标文件/路径（H7 root 视角）
```
/usr/vendor/lib64/passthrough/libmaleoon_v300.so        <- 真正实现（SONAME=libhvgr.so，/dev/hvgr0）
/usr/vendor/lib64/passthrough/libEGL_impl.so            -> libmaleoon_v300.so   (symlink)
/usr/vendor/lib64/passthrough/libGLESv1_impl.so         -> libmaleoon_v300.so   (symlink)
/usr/vendor/lib64/passthrough/libGLESv2_impl.so         -> libmaleoon_v300.so   (symlink)
/usr/vendor/lib64/passthrough/libGLESv3_impl.so         -> libmaleoon_v300.so   (symlink)
/usr/vendor/lib64/chipsetsdk/libEGL_impl.so             -> ../passthrough/libEGL_impl.so (symlink)
/usr/vendor/lib64/chipsetsdk/libGLESv1/2/3_impl.so      -> ../passthrough/... (symlink)
```
因为 chipsetsdk 的 symlink 最终都指向 `passthrough/libmaleoon_v300.so`，**只覆盖真实现文件**即可让所有视图 dlopen 失败：
```
bind mount 0字节/invalid 文件  ->  /usr/vendor/lib64/passthrough/libmaleoon_v300.so
```
> 为什么用 0 字节/invalid：让 `dlopen("libEGL_impl.so")` 真正失败，触发 `libEGL.so` 的
> `LoadVendorDriver Failed` → `LoadEgl_mesa` 回退分支。若换成"能 dlopen 但缺符号"的 stub，
> 前端可能停在 dlsym 失败分支而不回退（不确定），所以用**加载失败**最稳。

### 1.2 preinit 片段（可直接并入 v71+，风格同 task-17）
```c
/* /dby-rt/empty 由 initramfs 打包时提供（0 字节文件） */
static i64 mask_maleoon(void)
{
    i64 r = sys6(SYS_mount, (i64)"/dby-rt/empty",
                 (i64)"/usr/vendor/lib64/passthrough/libmaleoon_v300.so",
                 0, 4096 /*MS_BIND*/, 0, 0);
    mlog("mask maleoon", r);
    /* 可选：把 Vulkan Maleoon ICD 也屏蔽，强制 render_service 走 GLES/Mesa */
    /* sys6(SYS_mount, "/dby-rt/empty",
             "/usr/vendor/etc/vulkan/icd.d/vulkan_driver_v350.json", 0, 4096, 0, 0); */
    return r;
}
```
调用点：`mount vendor` 之后、B0 runner/render_service 启动之前（与 task-17 的 `vdi_inject()` 同一区域）。

### 1.3 建议的环境变量（B0 runner 的 service env，或 init service env）
| 变量 | 值 | 作用 |
|---|---|---|
| `MESA_LOADER_DRIVER_OVERRIDE` | `swrast`（或 `softpipe`） | 强制 Mesa 软件驱动（H7 gallium 未编入 llvmpipe；用 swrast/softpipe） |
| `GALLIUM_DRIVER` | `softpipe`（或 `swrast`） | 明确 gallium 软光栅 |
| `MESA_DEBUG` | `1` | 打开 Mesa 日志（hilog/串口可看到驱动选择） |
| `EGL_PLATFORM` | `surfaceless`（备选） | 若 OHOS platform 初始化失败时尝试 |
| `MESA_LOG_FILE` / `MESA_SHADER_CACHE_DIR` | `/cache/h7-bringup/mesa.log` / `/cache/h7-bringup/mesa-cache` | 证据落盘 |

> B0 runner 当前 `b0_common_env` 只设 PATH/LD_LIBRARY_PATH/HOME；需要在 `gen_service_table.py` 的
> `COMMON_ENV` 追加（或按服务 env）——本任务不改 b0-runner，仅给出建议。

## 2. 实验二：实验一 + DBY display VDI（上屏）

在实验一基础上叠加 task-17 的注入（**不是** DBY vendor 库）：
```
bind mount /dby-vdi/libdisplay_composer_vdi_impl.z.so
    -> /usr/vendor/lib64/libdisplay_composer_vdi_impl.z.so
bind mount /dby-vdi/libdisplay_buffer_vdi_impl.z.so
    -> /usr/vendor/lib64/passthrough/indirect/libdisplay_buffer_vdi_impl.z.so
chmod 0666 /dev/dri/card0（+ renderD128 若存在）
```
随后按 desktop-chain 顺序启动：samgr → hdf_devmgr → composer_host/allocator_host → render_service → foundation/WMS → SceneBoard。
验收看：
- `composer_host` 日志出现 `load vendor vdi library: libdisplay_composer_vdi_impl.z.so`（我们的库）；
- `render_service` 不再 2-6s AP_S_PANIC，且 `bootevent.renderservice.ready=true`（若事件链可用）；
- 物理屏出现我们的测试图/首帧（task-13 的 VDI 在无客户端 buffer 时会回退到预置色条）。

## 3. 若要尝试"DBY Adreno 库改名/bind 注入"（不推荐，记录用）

| 目标 H7 路径 | 塞入 DBY 文件 | 预期结果 |
|---|---|---|
| `/vendor/lib64/passthrough/libEGL_impl.so` | `libEGL_adreno.so` | dlopen 失败：bionic `libcutils.so/liblog.so` 等缺失；即使加载也无 OHOS wrapper dispatch ABI |
| `/vendor/lib64/passthrough/libGLESv3_impl.so` | `libGLESv2_adreno.so` | 同上，且 Android EGL/ANativeWindow 语义不可用 |
| `/vendor/lib64/passthrough/libmaleoon_v300.so` | `libGLESv2_adreno.so` 改名 | 同上 |
| `/vendor/etc/vulkan/icd.d/vulkan_driver_v350.json` | 指向 `vulkan.adreno.so` 的 json | OHOS Vulkan loader 加载 bionic ICD 失败（依赖 libnativewindow/libui/HIDL mapper，ABI/WSI 不兼容） |
| gralloc/composer HIDL | DBY `vendor.qti.hardware.display.*` | H7 无 Android HIDL/SurfaceFlinger；H7 display 是 HDF HDI，协议不同 |

**如果一定要做这种实验，最可能看到的是 `dlopen failed ... libcutils.so: cannot open shared object file` /
`undefined symbol`；不建议投入实机轮次。**

## 4. Stub 设计（不采用 DBY 库时的可选兜底）

若 Mesa 回退也失败、而 render_service 仅因 EGL 初始化失败而复位，可考虑两个 stub（musl 版，写在自己的 `.so`，bind 到 vendor 路径）：
1. **`libEGL_impl.so` stub**：导出 `eglGetDisplay`/`eglInitialize`/... 最小实现，返回错误/`EGL_NOT_INITIALIZED`；
   风险：render_service 可能把 EGL 失败当致命 → 仍复位；只适合定位而非长期方案。
2. **`libGLESv3_impl.so` stub**：同思路，导出常用 `gl*` 空实现。
这两条属于"定位崩溃点"的工具，不替代 Mesa/freedreno 方案；本任务没有实现它们（不在 `work/graphics-line/vendor-transplant` 写代码，保持只读分析）。

## 5. 回滚

- 实验一/二都只通过 preinit 的 bind mount 与 initramfs 资产生效；换回 stock `recovery_ramdisk` / 不注入即恢复。
- 不写设备分区，无持久修改；恢复流程与 task-5 基线哈希一致。
