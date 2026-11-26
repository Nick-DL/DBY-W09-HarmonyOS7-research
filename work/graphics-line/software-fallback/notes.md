# G4：软件渲染 / 自绘首帧兜底方案（H7 → DBY-W09）

- 任务：shared task-21（G4）。范围：**离线分析 + 可直接集成的首帧产物**；
  未碰实机、未修改 `work/boot-image/` 与 `work/b0-runner/`，所有写入都在
  `work/graphics-line/software-fallback/`。
- 背景：render_service 在 DBY 启动即触发内核级复位（root/uid1003、有无 VDI/fb 均复现，
  ROUND35–37），图形线并行做 syscall 探针定位（G2）与 DBY vendor 栈复用评估（G1）。
  本任务回答：**在 render_service 不能工作时，"首次启动 UI"的最低标准怎么交付**。
- 作者：mini-init-architect；日期：2026-11-09。

## 0. 结论（TL;DR）

**推荐兜底 = C1「preinit 自绘 H7 首帧」**：复用 recovery 里已有的 DRM 双 plane/fb 日志渲染代码，
把 H7 原生启动动画的最终品牌画面烘焙成 64 色 RLE（227 KB），由 preinit 在 DRM 初始化后
（约 2–4s）直接画到屏上，并叠加进度条/spinner/启动状态文字；10s 后自动切回原有实时日志页。
**不依赖 GPU、不依赖 H7 任何库/服务/字体服务、不启动 render_service**，与图形线其它任务互不阻塞。
所需改动：拷贝 1 个 `.h` + `fb_screen.h` 3 处小改 + 重建镜像 + **1 次刷机验证**。

| 方案 | 内容 | 工作量 | 测试预算 | 风险 | 结论 |
|---|---|---|---|---|---|
| **C1 自绘首帧（本任务）** | preinit 用 DRM 直接画 H7 启动图 + 文字 + 进度 | 已交付 90%；Lead 集成 0.5 人天 | **1 次** | 低（复用已上屏的日志渲染路径） | **推荐立即做** |
| C2 H7 原生 Skia CPU 2D | H7-musl 小工具用 `libskia_canvaskit` CPU raster 渲染真实 H7 字体/图形 → 我们的 DRM | +2–4 人天 | +1–2 次 | 中（musl/C++ ABI、字体配置） | 可选增强，非必须 |
| C3 让 render_service 软件渲染 | 自建 Mesa llvmpipe/OHOS EGL 强制 RS 走 CPU GL | +5–10 人天 | +3 次以上 | **高**（H7 无软 GL/软 Vulkan；复位根因未定） | **不推荐现在做** |

> 一句话回答任务三问：
> 1) **H7 render_service 没有 CPU/软件渲染路径**（只有 GL/VK GPU 后端，无软件参数/回退代码）；
> 2) **Skia CPU 渲染链在 DBY 可行**（CPU+内存即可，输出走我们自己的 DRM 直写），但只能渲染
>    "我们自己生成的内容"，不能复活 H7 的 RS/WMS/桌面；
> 3) **自绘最小首帧已做成可集成产物**（本文 §3），建议作为"首次启动 UI"最低标准先交付。

---

## 1. Q1：H7 render_service 是否支持 CPU/软件渲染？

**结论：不支持。** render_service 从架构上就是 GPU 合成器：启动时创建 GL 或 Vulkan 渲染上下文，
输出层走 `HdiBackend`（display composer HDI），没有任何"无 GPU 时降级到 CPU 合成"的开关或代码路径。
H7 系统里确实带了一套 Mesa，但它是 **GL-on-Vulkan（zink）**，最终仍要求 GPU Vulkan 驱动，
**不是软件渲染**。

### 1.1 依赖和后端证据（H7 供体 `/var/tmp/w10sys`）

`librender_service.z.so`（8.16 MB）关键 NEEDED（见 `data/h7-graphics-survey2.txt` §D、`survey6` §A）：

```
libEGL.so  libGLESv3.so  libvulkan.so  libskia_canvaskit.z.so  lib2d_graphics.z.so
libcomposer.z.so  libvsync.z.so  libsurface.z.so  librender_service_base.z.so ...
```

`librender_service_base.z.so` 里只有两种渲染上下文的实现/字符串：

```
RenderContextGL  ... "using OpenGL backend"
RenderContextVK  ... "using Vulkan backend" / "Vulkan physical device is null"
```

没有任何 `RenderContextCPU` / software 合成器；也搜不到 CPU 合成的开关参数。
`RSSystemProperties::systemGpuApiType_` 是编译期（GL/VK 二选一）决定的
（OpenHarmony 源码 [rs_system_properties.cpp](https://raw.githubusercontent.com/openharmony/graphic_graphic_2d/master/rosen/modules/render_service_base/src/platform/ohos/rs_system_properties.cpp)：
`#elif defined(ACE_ENABLE_GL) ... -> GpuApiType::OPENGL; #else VULKAN`，H7 两者都启用时由
`Drawing::SystemProperties::GetGpuApiType()` 选，**没有 CPU 选项**）。

### 1.2 只有"局部 CPU raster"痕迹，不是可用管线

`librender_service*` 里存在这些名字，容易被误读为"CPU 渲染"：

| 字符串 | 实际含义 | 能否用于整屏软件渲染 |
|---|---|---|
| `RSSurfaceOhosRaster` | 个别 CanvasDrawingNode 的 CPU raster Surface（先画后上传纹理） | 否 |
| `RSCanvasDrawingRenderNode::ProcessRenderContents: MakeRasterImage failed` | 无 GPU 上下文时 canvas 节点退化为 raster image | 否（单节点） |
| `RSSoftwareProcessor::Init mirroredScreen ...` | 镜像屏/DFX 的软件处理 | 否 |
| `RenderContextGL/VK` only | 整屏合成只有 GL/VK | — |

即：**没有一键"软件渲染模式"**；改 RS 增加 CPU 合成管线是周级改造，不在兜底范围。

### 1.3 H7 的 Mesa 是 GL-on-Vulkan，不是软渲染

H7 `system/lib64` 里有：

- `libEGL_mesa.so`（Mesa EGL，含 `LoadEgl_mesa`、`EGL_MESA_device_software`、`LIBGL_ALWAYS_SOFTWARE`、
  `MESA_LOADER_DRIVER_OVERRIDE`、`GALLIUM_DRIVER` 等字符串）；
- `libgallium-25.0.1.so`（15.6 MB）；
- OpenHarmony 的 EGL wrapper（`libEGL.so`）同时编译了 vendor 路径和 Mesa 路径：
  `LoadVendorDriver()` 里当 `gWrapperHook.useMesa` 成立时 `dlopen("libEGL_mesa.so")`，
  否则加载 `/vendor/lib64/egl/libEGL_impl.so` + `libGLESv{1,2,3}_impl.so`；
  H7 二进制里能看到切换参数 **`const.graphic.gl_to_vk_support`**。
  源码见 [egl_wrapper_loader.cpp](https://raw.githubusercontent.com/openharmony/graphic_graphic_2d/master/frameworks/opengl_wrapper/src/EGL/egl_wrapper_loader.cpp)。

但是 **这套 Mesa 不是软件光栅器**：

- OpenHarmony 的 mesa3d 构建参数（[build_ohos64.py](https://raw.githubusercontent.com/openharmony/third_party_mesa3d/master/ohos/build_ohos64.py)）：
  `-Dplatforms=ohos -Degl-native-platform=ohos -Dgallium-drivers=zink -Dvulkan-drivers=`
  → **只有 zink（GL over Vulkan）**，没有 llvmpipe/swrast/softpipe；
- H7 的 `libgallium-25.0.1.so` 实测字符串：`zink` 37 处、`llvmpipe` 0、`lavapipe` 0、`softpipe` 0，
  无 `*_dri.so` 驱动文件；
- H7 Vulkan 侧：`libvulkan.so` + Huawei Maleoon UMD（`/vendor/lib64/egl/libGLES.so -> libmaleoon_v300.so`，
  `/dev/hvgr0`、`/dev/hisi_perf_ctrl` 等），**没有任何软件 Vulkan ICD**
  （无 swiftshader/lavapipe；`/vendor/etc/vulkan/icd.d` 只有 maleoon 一项）。

因此：
`const.graphic.gl_to_vk_support=true` 只会把 GL 调用转成 `zink → Vulkan → Maleoon`，
在 DBY（无 Maleoon、无 Huawei HDF display、Vulkan 是 Adreno 的 bionic 栈）上依然走不通；
`LIBGL_ALWAYS_SOFTWARE=1` 也无效（没有软驱动可加载）。**H7 系统里不存在可用的 CPU GL/GLES。**

### 1.4 连 H7 开机动画都不能直接复用为兜底

`system/bin/bootanimation` NEEDED 包含 `librender_service_client.z.so`、`lib2d_graphics.z.so`、
`libskia_canvaskit.z.so`、`libmedia_foundation.z.so` → 它是 render_service 的客户端，
**必须先有可用的 RS** 才能显示。它自身的素材（`sys_prod` 的 `cust_bootvideo.mp4`、`particle*.sut`）
可以离线提取（见 §3.2），但程序不能当兜底。

### 1.5 如果一定要让 render_service 用 CPU，剩下的两条路（都不建议现在做）

1. **DBY Adreno vendor 图形栈移植**（G1 任务在做的路线）：把 DBY 的 `libEGL_adreno`/Vulkan/gralloc
   以某种兼容层接到 H7 的 EGL wrapper 上。DBY 是 `ro.build.flavor=ohosqssi` 但 vendor 是
   Android SDK31 的 bionic 栈（`libc.so` ABI/命名空间与 H7 musl 不同），这是 G1 的核心难点；
   且即使 GL 通了，RS 复位根因（G2/G3 还没定）仍可能触发复位。
2. **自建软件 GL**：用 OH 的 mesa3d 构建系统加 `-Dgallium-drivers=llvmpipe,swrast`，
   保留 `platforms=ohos`，把 `libEGL_mesa/libgallium` 注入 H7 并让 EGL wrapper 走 Mesa 分支。
   工作量 5–10 人天 + 多次测试，llvmpipe 在 1600×2560 上单帧可能数百 ms~秒级，
   而且 RS 还需要 HDI composer/HDF display 路径可用——**在 G1/G2/G3 没结论前不要投入**。

> 建议：把 render_service 的"复活"留给 G1/G2/G3；本兜底保证"哪怕图形栈永远修不好，
> 我们也能有 H7 品牌的首次启动 UI"。

---

## 2. Q2：Skia CPU 渲染链在 DBY 的可行性

**结论：技术上可行，但有边界——它能给"我们自己的程序"提供 H7 级的 CPU 2D 渲染能力，
不能给 render_service/WMS/桌面提供软件后端。**

### 2.1 H7 里有什么

- `libskia_canvaskit.z.so`（12.4 MB，Skia m133）：包含完整 CPU raster 能力：
  `SkSurfaces::Raster`/`SkSurface::MakeRaster`、`SkRasterPipeline`、`SkBitmap`、
  `SkImage_Raster`、PNG/JPEG/WebP codec、`SkFontMgr_New_OHOS`、
  `/system/etc/fontconfig_ohos.json`、`/system/etc/productfontconfig.json`。
  同时它也链接 GPU 后端（`GrDirectContext::MakeGL/MakeVulkan`）。
- `/system/fonts` 有完整 HarmonyOS 字体（`HarmonyOS_Sans*.ttf`、`HYQiHeiL3.ttf`、HMOS emoji 等）。
- 结论：**"只用 CPU+内存做 2D 光栅化 + 文本渲染"所需的库和数据都在 H7 系统里**。

### 2.2 运行它需要的环境（难点在这里）

- 它是 **H7 musl + libc++（`std::__h` 命名空间）** 的 aarch64 动态库，不能静态链接进我们的
  freestanding 二进制；需要一个 **H7-musl 目标的小程序**：
  - 编译：clang + OpenHarmony 的 musl/libc++ 头文件（可从 OH 源码取），`-target aarch64-linux-ohos`
    （或手工指定 musl sysroot），链接时用供体的 `.so`（或直接 `dlopen`）；
  - 运行：在 chroot `/usr` 的 H7 root 内，`LD_LIBRARY_PATH=/system/lib64`，用 H7 的
    `/lib/ld-musl-aarch64.so.1` 加载；字体用 `fontconfig_ohos.json` + `/system/fonts`。
- 这比"freestanding C 自绘"多 2–4 人天（工具链/头文件、C++ ABI、字体管理、buffer 接口）。

### 2.3 像素怎么上屏：直接 DRM，不必走 composer VDI

我们已经有现成的 DBY DRM 写屏代码：`work/graphics-vdi/prototype/src/drm_backend.cpp`
（GETRESOURCES→connector/encoder/crtc→create/map dumb→addfb→SETCRTC，任务-13 已在 DBY 上
用 `dby_vdi_selftest` 验证过四色条上屏）。所以：
**Skia CPU 光栅化到内存（XRGB8888）→ 我们的 DRM dumb buffer 直写 → SETCRTC** 即可，
不依赖 H7 SurfaceBuffer/composer HDI（那要等 G1/G2 打通）。
如果后续要"让 H7 用这些像素"，再走 H7 `libsurface`/composer VDI，工程量另计。

### 2.4 它能/不能做什么

- **能**：用真实的 HarmonyOS 字体和 Skia 图形画首帧/启动动画帧/演示页（比 freestanding 的
  font8x16 漂亮得多），甚至可以离线渲染 H7 的资源图（`cust_bootvideo` 帧、启动图）；
- **不能**：让 H7 的 WMS/SceneBoard/launcher 跑起来。那些是"活"的 H7 UI，依赖 RS 的
  GPU 渲染上下文与合成管线；CPU Skia 只能画"我们生成的内容"，不能替代 RS。

### 2.5 判定与工作量

| 项 | 结论 |
|---|---|
| 最小验证 | 一个 H7-musl 程序：Skia CPU 画 "HarmonyOS 7 / DBY-W09 + 真实字体" → DRM 上屏；1 次刷机 |
| 工作量 | 2–4 人天（构建工具链 1–2 天、字体/buffer 1 天、集成 1 天） |
| 风险 | musl 头文件/ABI 不匹配、fontconfig 依赖设备文件、H7 libc++ 版本差异 |
| 建议 | 在 C1 交付后再做（作为"更好看的首帧/启动动画"增强），本次不占用测试预算 |

---

## 3. Q3：自绘最小首帧方案（已交付，推荐）

### 3.1 方案与效果

在 preinit 的 DRM 渲染子进程里增加一个"首帧页"：
- 用 **H7 原生启动动画的最终品牌画面**（`cust_bootvideo.mp4` 最后一帧：HarmonyOS +
  "Powered by OpenHarmony"，加上 HUAWEI 字标）作为全屏底图；
- 叠加本机信息（`HarmonyOS 7 for HUAWEI MatePad 11 (DBY-W09)`、中文"正在启动 HarmonyOS"、
  `H7 user space bring-up | recovery test image`）；
- 运行时叠加进度条 + 12 点 spinner + `t=..s procs=.. alive=.. starting H7 user space...`
  （procs/alive 直接复用 preinit 已有的进程扫描结果）；
- `SPLASH_SECONDS=10` 后自动切回原来的实时日志页（保留全部调试信息）。

预览（1600×2560，实际面板分辨率；`assets/splash-h7-rle-preview-1600x2560.png` 为 RLE 解码结果，
与设备上会显示的像素一致）：

![splash preview](assets/splash-h7-rle-preview-1600x2560.png)

> 说明：上图是从 **RLE 数据反解**出来的（不是设计稿），Host C 解码器与它逐像素一致（§6 验证）。

### 3.2 素材来源（全部离线从供体提取）

H7 的默认启动动画不是 `bootanimation.zip`，而是 `sys_prod/etc/bootanimation/cust_bootvideo.mp4`
（2800×1840@60fps、8s、H.264）：黑底 → HUAWEI 字标浮现 → 星尘粒子 → HarmonyOS 字标 →
"Powered by OpenHarmony"。本方案提取：

| 素材 | 提取方式 | 本目录文件 |
|---|---|---|
| HUAWEI 字标 | `ffmpeg -vf select=eq(n\,240)` 截帧 + 亮度 bbox 裁剪 | `assets/h7-huawei-wordmark.png` |
| HarmonyOS + Powered by | `-vf select=eq(n\,479)`（最后一帧）+ 裁剪 | `assets/h7-boot-final-card.png` |
| 组合/排版 | Pillow + 供体 `HarmonyOS_Sans*.ttf` / `HarmonyOS_Sans_SC.ttf` | `scripts/make_splash_asset.py` |
| 设备像素格式 | 全屏 1600×2560 XRGB8888 | — |

> 素材来自供体 HarmonyOS 7 固件，仅用于本机移植验证；对外发布需替换为纯文字/自制图形
> （生成器里删掉两处 paste 即可）。

### 3.3 技术实现（为什么能塞进 initrd 且无依赖）

- **图像编码**：1600×2560 全屏若原样存 16 MB；本方案用 64 色调色板 + **逐行 RLE**
  （count u16 + 调色板索引 u8）→ **227,138 B**（72,298 个 run，2560 行），C 源码头文件
  576 KB（编译后 rodata ~230 KB）。initramfs 增加 < 0.3 MB，recovery_ramdisk 分区 36 MiB 余量充足。
- **C 解码器**：`fb_splash_draw()` 逐行按 run 展开到 preinit 的 DRM dumb buffer（XRGB8888），
  若面板分辨率不为 1600×2560 自动按整数倍最近邻缩放；`fb_splash_overlay()` 只做矩形/文本
  叠加（复用 `fb_fill`/`fb_text`/`fb_u2s`），不需要字体服务。
- **复用现有 DRM 代码**：preinit 的 `fb_screen.h` 已经实现 DBY 需要的
  GETRESOURCES→connector/encoder→CREATE_DUMB×2→MAP_DUMB→ADDFB→SETCRTC 双缓冲 + `PAGE_FLIP`
  实时日志页（所有此前测试镜像都已上屏验证）；本方案只是替换 `fb_render_frame()` 前 10 秒的绘制内容，
  **不新增 DRM master、不新增进程、不新增挂载**，风险最低。
- **备选独立形态**：同样的 RLE asset + 解码逻辑可以做成独立静态二进制（复用
  `work/graphics-vdi/prototype/src/drm_backend.cpp`），由 preinit 的 VDI hook 在 B0 hook 之前
  fork/exec（类似 `dby_vdi_selftest` 的方式）。适合"不修改 fb_screen.h"的场景，但会与 preinit
  的 fb 子进程争 DRM master，需要错开时序（+0.5 人天）；**不作为首选**。

### 3.4 挂接方式（谁触发、何时显示）

1. **谁触发**：preinit 在挂载完成/DRM 初始化后 fork 的 `fb_screen_child()`（现有代码，约 2–4s）。
   不改这个进程的生命周期，只改它每秒绘制的"页面内容"。
2. **何时显示**：`sec < SPLASH_SECONDS(10)` 显示首帧页；`sec >= 10` 起切回日志页。
   `fb_dump_ppm()` 在 sec=5 抓拍 → `/cache/h7-bringup/fb-snap.ppm` 正好是首帧页证据。
3. **后续交接**：若将来 render_service 真的起来并开始 SetCRTC，preinit 的 fb 子进程会和它抢
   DRM master（现有代码也有同样问题，属已存在限制）；届时在 render 起来后给 preinit 加
   `/no-fb`（v72 已支持禁 fb 子进程）或缩短首帧时长即可。**本次不影响该问题**。
4. **调试开关**：加 `/no-splash` 空标记即回到纯日志页（无需重编，见集成说明 §1.3）。
5. **与现有 VDI/selftest 的关系**：v72 的 `dby_vdi_selftest`（SELFTEST_ON 时 5s 彩条）在
   fb 子进程启动之前运行；随后 fb 子进程接管并在首帧页显示我们的画面——互不冲突。

### 3.5 工作量（已交付 vs Lead 剩余）

- **已完成（本目录）**：素材提取、排版渲染、RLE 编码、C 解码/overlay 代码、
  期望图/RLE 指纹、Host 逐像素验证、`fb-snap.ppm` 对比脚本、集成说明（本文 §7 / integration/）。
- **Lead 剩余（约 0.5 人天）**：拷 `data/splash_section.h` → `work/boot-image/h7/`；
  `fb_screen.h` 3 处小改（include、首帧分支、（可选）/no-splash）；重建并刷 1 次。
  详细步骤：`integration/README-splash-integration.md`。

### 3.6 风险与回退

| 风险 | 影响 | 缓解 |
|---|---|---|
| 首帧页遮住前 10s 启动日志 | 调试信息晚 10s 可见 | `/no-splash` 标记；或 `SPLASH_SECONDS` 改小/改 0 |
| Lead 的 `fb_screen.h` 版本漂移 | 补丁锚点不匹配 | 集成说明用函数级锚点（`fb_u2s`/`fb_render_frame`），并给可粘贴代码 |
| init ELF 体积 +230 KB | 若构建脚本有体积断言 | 放宽断言即可；分区余量 >30 MB |
| 品牌素材版权 | 对外发布风险 | 仅本机验证；发布版删两处 paste 改纯文字 |
| DRM 状态异常（个别设备 panel 未亮） | 首帧不可见 | 现有日志页同样依赖 DRM，此前已多次上屏成功，风险等同现状 |
| 与未来 render_service 抢 DRM | 交接时闪/花 | 已有 `/no-fb` 机制；render 稳定后按集成说明切换 |

---

## 4. 实机验证计划（1–2 次测试，均由 Lead 执行）

### 测试 1（必做，1 次刷机）——首帧交付验证

**镜像**：Lead 现有候选镜像流程 + splash 集成（不引入 VDI/B0 之外的新组件；也可与
v79/B0-M2 镜像合并，互不冲突）。

**步骤**：刷 recovery_ramdisk → 观察屏 → 轮询回 Android → 采集 `raw/cache-h7-bringup/`。

**期望证据（通过标准）**：

| # | 证据 | 位置/方式 |
|---|---|---|
| E1 | 2–4s 屏上出现 H7 启动图（HUAWEI/HarmonyOS/中文/进度条/spinner），不是纯黑/纯日志 | 目视/拍照（可让测试者拍摄 5s 时屏幕） |
| E2 | 10s 后切回实时日志页 | 目视；或 sec=12 抓拍 |
| E3 | `/cache/h7-bringup/fb-snap.ppm`（sec=5）与期望首帧**逐像素一致** | 拉回后跑 `python3 work/graphics-line/software-fallback/scripts/compare_fb_snap.py <fb-snap.ppm>` → `RESULT: PASS` |
| E4 | H7 init / param / B0 时间线与上一版镜像一致，无新增复位 | kmsg `[H7MLOG]`、probe 日志 |
| E5 | 280s deadman 正常回 Android | 刷机脚本轮询 |

**失败解释**（先查这些再归因）：
- 纯黑/花屏：DRM 模式未建立（看 kmsg `drm display ready` / `fb0 fallback`）；
- 出现界面但不是首帧：`splash_section.h` 没被编进去或 include 顺序错（首帧分支未生效）；
- fb-snap 是日志页：拍在 >=10s（改抓拍时间点）或首帧被提前覆盖；
- 首帧有但布局错乱：检查 fb_snap 尺寸（fb_dump_ppm 是 800×1280 降采样），
  `compare_fb_snap.py` 会打印尺寸/差异区域。

### 测试 2（可选，1 次刷机）——动画/交接/回退稳定性

把 preinit 抓拍点改成 `sec=2/7/12`（供 3 张不同名字的 PPM），验证：
1. sec=2 首帧已出现（进度 6%）；2. sec=7 进度/Spinner 动起来；3. sec=12 已切日志页；
4. 同一构建在 initrd 放 `/no-splash` 时回到纯日志页（E2E 回退开关）；
5. 连续 280s 无复位（首帧与 deadman/logger 共存）。

→ 只在"测试 1 首帧显示但有细节问题"或 Lead 想验证动画/回退开关时使用，否则 **1 次测试即可交付**。

---

## 5. 与图形线其它任务的关系与建议顺序

- **G1（DBY vendor 图形栈复用）**：若 G1 成功 → render_service 才有机会活；本兜底仍值得保留
  （首帧是最终 UI 的最后保障）。两者写入范围不重叠。
- **G2/G3（render 复位定位）**：只有知道复位是否由 GPU/HDI 触发，才能判断"软件 GL 是否可能救 RS"；
  **在 G2/G3 结论前不要投入 C3**。
- **G4（本任务）**：C1 可立即并行；不消耗图形栈实验的镜像（可合并进任意候选镜像）。
- **建议节奏**：本次测试预算先给 C1（1 次）拿"首次启动 UI"保底交付；随后按 G1/G2/G3 的结论
  决定是否追加 C2（更好看）或 C3（救 RS）。

---

## 6. 离线验证记录（全部通过）

| # | 验证 | 结果 | 证据 |
|---|---|---|---|
| 1 | 素材提取（boot video 480 帧/最终帧裁剪） | PASS | `assets/video-frames/`、`assets/h7-*.png`、`data/h7-graphics-survey5.txt` |
| 2 | RLE 编码 → 解码 == 源图（逐行/逐像素） | PASS | `data/splash-decode-check.txt`（fnv1a32 `0xb195b46e`） |
| 3 | Host C 解码器（与 preinit 同一份 C 代码/数据）== Python 解码结果 | **逐像素一致（0 差异字节 / 12,288,000）** | `prototype/build/splash-host.ppm`、`assets/splash-h7-rle-preview-1600x2560.png`、`scripts/verify_splash.sh`、`data/offline-verification.txt` |
| 4 | `compare_fb_snap.py` 自测（模拟 fb-snap 的 PASS/FAIL 两路） | PASS | `scripts/selftest_compare.sh`、`prototype/build/snap-ok|snap-bad/`、`data/offline-verification.txt` |
| 5 | H7 图形栈证据扫描（6 份 survey，覆盖 render_service/EGL/Mesa/Vulkan/bootanimation/skia/fonts/DRM 代码） | PASS | `data/h7-graphics-survey{,2,3,4,5,6}.txt` |
| 6 | 产物哈希（可复现） | — | `data/splash-hashes.txt` |

复现命令（WSL，项目根）：

```bash
G4=work/graphics-line/software-fallback
python3 $G4/scripts/make_splash_asset.py     # 生成 splash_section.h + 预览 + 指纹
bash    $G4/scripts/verify_splash.sh         # host 解码 == RLE 预览（逐像素）+ sha256
bash    $G4/scripts/selftest_compare.sh      # fb-snap 对比脚本自测
bash    $G4/scripts/survey_h7_graphics.sh    # （可选）重跑证据扫描
```

> 素材提取/渲染工具：WSL 里用 `apt-get install ffmpeg python3-pil` 安装（仅分析工具，未改工作区源码）。

**产物哈希（2026-11-09）**：

```
data/splash_section.h                            600f37478e56a403085cfb3f2fc6f0f29d7b80caef9d254db5f12e294e5e090b
assets/splash-h7-1600x2560.png                   b22b84049dc52b4957f11609c5530d7fb8315f0e4b8a7908d7b690763e1ba41c
assets/splash-h7-rle-preview-1600x2560.png       54fb4802a78892f4db19bce1e4b850498ce12e2cac2676c4eba5f7c2784f2ad5
（RLE payload 227,138 B；头文件 576 KB；解码索引缓冲 fnv1a32 0xb195b46e）
```

---

## 7. 本目录产物清单

```
notes.md                                  本文
integration/README-splash-integration.md  给 Lead 的集成步骤（拷贝+3处改动+测试标准）
data/splash_section.h                     可直接编入 preinit 的首帧数据+解码/overlay（核心交付物）
assets/splash-h7-1600x2560.png            首帧设计全图（1600x2560）
assets/splash-h7-rle-preview-1600x2560.png  RLE 解码结果（与设备显示一致，用于对比）
assets/h7-huawei-wordmark.png             从 boot video 第 240 帧提取的 HUAWEI 字标
assets/h7-boot-final-card.png             从 boot video 最后一帧提取的 HarmonyOS 品牌卡
assets/fig_logo_*.png                     供体 settings logo（Huawei flower/wordmark）
assets/cust_bootvideo.mp4、video-frames/、transition-frames/  供体启动动画素材与抽帧
data/h7-graphics-survey*.txt              6 份 H7 图形栈证据扫描（render/EGL/Mesa/Vulkan/skia/fonts/DRM）
data/splash-decode-check.txt、splash-hashes.txt  验证指纹/哈希
scripts/make_splash_asset.py              素材→排版→RLE→头文件 生成器（可复跑）
scripts/verify_splash.sh                  host C 解码 vs RLE 预览 逐像素校验
scripts/compare_fb_snap.py                设备 fb-snap.ppm 与期望首帧对比（Lead 测试用）
scripts/selftest_compare.sh               compare_fb_snap 自测
scripts/survey_h7_graphics.sh ...         证据扫描脚本（6 份）
prototype/host_splash_test.c              host 解码器（与 preinit 同一份 C 代码/数据）
```

## 8. 参考/引用

- 本任务证据：`data/h7-graphics-survey{,2..6}.txt`、`data/splash-decode-check.txt`
- 供体 H7 树：`/var/tmp/w10sys`、`/var/tmp/w10mnt-vendor`、`/var/tmp/w10mnt-sys_prod`
- DBY DRM 写屏原型与 selftest：`work/graphics-vdi/{design.md,selftest.md,prototype/}`
- 现有 preinit DRM 日志渲染：`work/boot-image/h7/fb_screen.h`（`fb_render_frame` / `fb_screen_child`）
- OpenHarmony 源码引用：
  [rs_system_properties.cpp](https://raw.githubusercontent.com/openharmony/graphic_graphic_2d/master/rosen/modules/render_service_base/src/platform/ohos/rs_system_properties.cpp)、
  [egl_wrapper_loader.cpp](https://raw.githubusercontent.com/openharmony/graphic_graphic_2d/master/frameworks/opengl_wrapper/src/EGL/egl_wrapper_loader.cpp)、
  [mesa3d build_ohos64.py](https://raw.githubusercontent.com/openharmony/third_party_mesa3d/master/ohos/build_ohos64.py)、
  [mesa3d BUILD.gn](https://gitcode.com/openharmony/third_party_mesa3d/blob/weekly_20260608/BUILD.gn)
- 图形线其它任务证据（只读参考）：`work/graphics-line/static-re/`（G2/G3）、
  `work/graphics-line/vendor-transplant/raw/dby/`（G1 已拉的 DBY vendor 图形清单）、
  `work/graphics-line/syscall-probe/`（G3）
