# G4 自绘首帧：preinit 集成说明（给 Lead 应用，约 30–60 分钟 + 1 次刷机）

> 本目录（`work/graphics-line/software-fallback/`）由 mini-init-architect 生成；
> 按任务约束**未修改** `work/boot-image/`，Lead 按本文把 2 个文件/3 处小改动应用进
> 现有 preinit 构建即可。产物与离线验证见 `../notes.md`。

## 0. 要拷的文件

| 源（本目录） | 目标（Lead 的 boot-image 构建目录） | 大小 |
|---|---|---|
| `data/splash_section.h` | `work/boot-image/h7/splash_section.h` | ~580 KB（C 源码；编译后 rodata ~230 KB） |
| （可选预览，不参与构建） | `assets/splash-h7-rle-preview-1600x2560.png` | ~116 KB |

`data/splash_section.h` 内含：64 色调色板、逐行 RLE 数据（2560 行 / 72,298 run /
227,138 B）、`fb_splash_draw()`、`fb_splash_overlay()` 两个 static 函数。无外部依赖。

## 1. 修改 `work/boot-image/h7/fb_screen.h`（3 个小改动）

### 1.1 在 `fb_u2s()` 之后插入 include

找到：

```c
static int fb_u2s(char *out, i64 v) {
    ...
    out[n] = 0;
    return n;
}
```

在它的结束 `}` 之后插入：

```c
/* ---- G4 self-drawn H7 first frame (fallback; no GPU / no H7 libs) ---- */
#include "splash_section.h"
```

> 必须在 `struct fb_screen` / `fb_wr32` / `fb_fill` / `fb_text` / `fb_u2s` 之后，
> 因此这个位置是唯一正确位置；`splash_section.h` 有 include guard，重复包含安全。

### 1.2 在 `fb_render_frame()` 开头插入首帧分支

找到（`fb_render_frame` 内的 kmsg 收集段）：

```c
    static char tailbuf[20000];
    i64 n = fb_read_tail(fb_kmsg_path, tailbuf, sizeof(tailbuf));
    fb_collect(tailbuf, n, 1);
    if (g_nlines < 10) fb_collect(tailbuf, n, 0);
```

在它之后、`fb_fill(s, 0, 0, s->w, s->h, 0x000c1420);` 之前插入：

```c
    if (sec < SPLASH_SECONDS) {
        fb_splash_draw(s);
        fb_splash_overlay(s, sec, ps->total, ps->alive);
        return;
    }
```

### 1.3（可选，推荐）`/no-splash` 调试开关

在 `fb_screen_child()` 里、进入 `for (;;)` 循环之前插入：

```c
    int splash_secs = (open_rd("/no-splash") < 0) ? SPLASH_SECONDS : 0;
```

并把 1.2 的条件改为 `if (sec < splash_secs)`。
这样调试时只要构建镜像时放一个空的 `/no-splash` 文件（harness-v2 的
`--extra-file` 或 cpio 里 add），就回到纯日志页，**不需要改代码/重编**。

## 2. 重建并刷机

用 Lead 现有流程重建 recovery_ramdisk 镜像（`build_h7_dsNN.sh` 或 harness-v2
`build_probe_image.sh`；把 `splash_section.h` 放在与 `fb_screen.h` 同目录即可，
编译器 `#include "..."` 相对当前文件解析，无需改 include 路径）。

```powershell
# 刷入（只动 recovery_ramdisk）
powershell -ExecutionPolicy Bypass -File work\flash-session\run_recovery_test.ps1 `
  -Image <新镜像绝对路径> -Tag g4-splash1
# 采集（含 /cache/h7-bringup/fb-snap.ppm）
powershell -ExecutionPolicy Bypass -File work\harness-v2\collect\collect_and_report.ps1 -Tag g4-splash1
```

## 3. 通过标准（1 次刷机）

| # | 检查 | 方式 |
|---|---|---|
| 1 | 开机约 2–3s 后屏上出现 H7 启动图（HUAWEI / HarmonyOS / Powered by OpenHarmony / 中文“正在启动 HarmonyOS”/ 底部进度条与 spinner） | 目视/拍照 |
| 2 | 约 10s 后自动切回原来的实时日志页（`HARMONYOS 7 PORT DBY-W09 ... LIVE BOOT LOG`） | 目视；fb-snap @30s |
| 3 | preinit 在 sec=5 抓拍的 `/cache/h7-bringup/fb-snap.ppm` 与期望首帧**逐像素一致** | `python3 work/graphics-line/software-fallback/scripts/compare_fb_snap.py <拉回的 fb-snap.ppm>` → `RESULT: PASS` |
| 4 | H7 init / B0 / param 时间线与上一版镜像一致，无新增复位 | kmsg `[H7MLOG]` 与 probe 日志 |
| 5 | 280s deadman 正常回 Android（首帧绘制不干扰启动链） | 刷机脚本轮询结果 |

说明：preinit 的 `fb_dump_ppm()` 在 sec=5/30/90/150/240 各存一张 `fb-snap.ppm`；
sec=5 正好是首帧页，sec=30 是日志页 —— 一张 `fb-snap.ppm`（最后一个时间点覆盖写）
若要两个都拿到，可在 Lead 侧把 dump 时间点改成 `2, 7, 12`（首帧/进度/日志各一张），
这是本次 1 次测试建议的附加改动（可选，2 行）：
```c
        if (sec == 2 || sec == 7 || sec == 12 || sec == 90 || sec == 240)
            fb_dump_ppm(&cur, fb_snap_path);
```
（`fb_snap_path` 固定文件名会被覆盖；如需保留多张，改为 `/cache/h7-bringup/fb-snap-<sec>.ppm`，
由 Lead 决定；只影响采集便利性，不影响首帧功能。）

## 4. 回退

- 不放 `splash_section.h` / 不改 `fb_screen.h` 即回到原样（本目录产物不参与构建）；
- 或加 `/no-splash` 空文件（1.3）后重建；
- 或把 `SPLASH_SECONDS` 改回 0（默认在 `splash_section.h` 顶部，一行）。

## 5. 已知注意事项

1. **DRM 双缓冲**：首帧每秒重绘到 `drm.mem[drm.next]` 后 `fb_drm_commit2()`，与现有日志页路径完全一致，
   不新增 DRM master/性能风险；无需 page-flip 队列。
2. **首次显示时间**：首帧在 preinit 的 DRM 初始化成功后才可见（约 2–4s，与现有日志页相同）。
   若希望更早，只能改 preinit 更早调用 DRM init（不建议，本次不涉及）。
3. **资源体积**：init 的 rodata 增加约 230 KB；cpio/gz 实测增长预计 < 150 KB（recovery_ramdisk 分区 36 MiB，
   当前镜像余量 > 30 MB，无风险）。若 Lead 的构建脚本有 200 KB 级 ELF 体积断言，需要相应放宽。
4. **商标/素材**：HUAWEI/HarmonyOS 图形取自供体 H7 原生启动动画（`cust_bootvideo.mp4` 第 240 帧与最后一帧），
   仅用于本机移植验证；若要发布/对外，删掉这两张图、改用纯文字版（生成器里两行 paste 直接删即可）。
5. **与 render_service 无关**：本方案不启动 render_service、不依赖 composer/HDF/GPU，
   因此与图形线其它任务（G1 vendor 移植、G2/G3 复位定位）互不阻塞，可并行。
