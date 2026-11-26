# O2：多页可交互 OOBE 渲染器（preinit DRM 自绘 + 触摸输入）

- 任务：shared task-23（O2）。范围：**离线实现 + 可集成代码 + 离线验证**；未碰实机，
  未修改 `work/boot-image/`、`work/b0-runner/` 或 task-22 的产物；本目录
  `work/oobe-ui/renderer/` 之外无写入。
- 目标：在 DBY-W09 的 recovery/preinit 环境里，用自绘方式显示 **4 页可交互 HMOS7 OOBE**
  （欢迎 → 语言选择 → 网络/Wi-Fi → 设置完成/进入桌面），底部进度点；有触摸就交互，
  没触摸就自动演示，保证"能看到 OOBE 界面"。
- 视觉：H7 深色 + 主色 `#0A59F7` 风格（H7 真实 OOBE 主色，取自 task-22
  `work/oobe-ui/OOBE-FLOW.md` 对 `resources.index` 的提取）；背景取自 H7 OOBE 原生
  `ball_bg_port.mp4` 的球体光影帧（压暗 + 蓝色调）；中文字体用供体
  `HarmonyOS_Sans_SC.ttf` 离线排版烘焙（运行时不需要字体服务）。

## 0. 一句话

交付 `oobe_ui.h` + `oobe_ui_assets.h` 两个头文件：在现有 `fb_screen.h` 的 DRM 屏显子进程里
**2 处小改**即接管为 4 页 OOBE；有 `/dev/input/eventX` 触摸设备就解析 type-B multitouch
（BTN_TOUCH/ABS_MT_*），无触摸则每 3–5s 自动切页；触控点击可切页/选语言/选 Wi-Fi/进入桌面。
离线 161 项自测 + 集成编译验证全部通过，每页预览图见 `previews/`。

## 1. 预览（设备上显示的就是这些，由同一份 C 代码渲染）

![4-page contact sheet](previews/oobe-contact-sheet.png)

| 文件 | 内容 |
|---|---|
| `previews/oobe-1-welcome-auto.png` | 欢迎页（自动演示模式，HUAWEI/HarmonyOS + "欢迎使用") |
| `previews/oobe-2-language-zh.png` / `oobe-2-language-en.png` | 语言选择：简体中文 / English 高亮态 |
| `previews/oobe-3-network-wifi0.png` / `oobe-3-network-skip.png` | 网络页：Wi-Fi 列表选中 / "跳过，稍后连接" 选中 |
| `previews/oobe-4-done-zh.png` / `oobe-4-done-en.png` / `oobe-4-done-entered.png` | 设置完成（简/英摘要）与点击"进入桌面"后的演示 toast |
| `previews/oobe-1-welcome-touch.png` | 触摸反馈：点击 ripple + 底部调试行（raw/mapped 坐标） |

预览由 `scripts/verify_oobe.sh` 用 host harness 渲染 C 代码生成，设备上仅差 DRM/字体点阵细节。

## 2. 页面流与交互

```
[0] 欢迎页  --开始设置-->  [1] 选择语言  --下一步-->  [2] 网络连接  --下一步-->  [3] 设置完成
     ↑                        │  中文/English 高亮          │ Wi-Fi 0/1/2 或"跳过"        │
     └────────返回────────────┘         └──────返回──────────┘         "进入桌面"→演示 toast
  底部 4 个进度点（当前页 #0A59F7，已过页浅蓝，未到页空心）
```

| 页面 | 可点区域（1600×2560 UI 坐标） | 行为 |
|---|---|---|
| 欢迎 | "开始设置"按钮 (400,1600,800,112) | 进入语言页 |
| 语言 | 卡片 简体中文 (240,700,1120,180) / English (240,920,1120,180) | 高亮选择（保持在本页） |
| 语言 | "下一步" (400,1900,800,112) / "返回" (52,258,150,110) | 进入网络页 / 返回欢迎 |
| 网络 | Wi-Fi 行 0/1/2 (180,700+200i,1240,160)、"跳过，稍后连接" (180,1320,1240,130) | 选中高亮（模拟列表，不代表真实扫描） |
| 网络 | "下一步" (400,1900,800,112) / "返回" | 进入完成页 / 返回语言 |
| 完成 | "进入桌面" (400,1500,800,112) | 显示"已进入桌面（演示版）"toast + kmsg 记录 |

**自动演示**（未检测到触摸/从未触摸）：
`欢迎 4s → 语言（先中文 2s 再 English 2s）→ 网络（每 1.2s 轮换 Wi-Fi0/1/2/跳过，共 4.8s）
→ 完成 5s → 回到欢迎`，循环；屏幕底部提示"自动演示中 · 未检测到触摸"。
一旦检测到触摸事件，自动演示停止；若之后 15s 没有成功点击，自动恢复逐页推进（保证不卡死）。

## 3. 运行机制（为什么不需要 H7 图形栈）

1. 仍由现有 preinit 的 `fb_screen_child()` 进程持有 DRM master（1600×2560、双缓冲
   `fb_drm_commit2`）；OOBE 只是把它的每秒日志页换成"OOBE 帧循环"，不新增进程/挂载。
2. 启动顺序：DRM 初始化成功 → `fb_oobe_run()`：
   - 先显示 3s 已验收的 splash（复用 `splash_section.h` 的 `fb_splash_draw/overlay`，
     `OOBE_SPLASH_SECS` 可改）；
   - 之后进入 OOBE 循环：输入扫描/读取 → 状态机 → 需要时重绘 → commit（约 35–40ms/tick，
     只在状态变化/ripple 动画时重绘，静止时 CPU 近零）。
3. 渲染：1 张共享背景（1600×2560，H7 球体光影压暗） + 每页元素 alpha 精灵（调色板 + 4-bit
   透明度 + 逐行 RLE，见 `assets/asset-stats.txt`）；元素/坐标/命中框都由
   `tools/gen_oobe_assets.py` 生成到 `oobe_ui_assets.h`，C 侧数据驱动，不会与设计漂移。
4. 输入：
   - 扫描 `/dev/input/event0..19`，用 `EVIOCGBIT`/`EVIOCGABS` 找带
     `ABS_MT_POSITION_X/Y`（type-B）或 `ABS_X/Y`（protocol-A）的设备，记录 min/max；
   - 每 tick 非阻塞 read `struct input_event`（aarch64 24 字节），解析
     `BTN_TOUCH`、`ABS_MT_SLOT/TRACKING_ID/POSITION_X/Y` 与 `SYN_REPORT`；只处理 slot 0，
     滑动手势不当作点击；
   - 原始坐标按 `EVIOCGABS` 范围线性映射到 1600×2560，可选轴交换/翻转（见 §5 校准）；
   - 触摸设备可能是 ueventd 之后才出现：**每 5s 重新扫描**（无设备时），晚到的触摸屏也能用。
5. 触摸调试：底部一行小字 `touch devs=N raw=x,y map=x,y page=P`（ASCII，复用 preinit 的
   `font8x16`），只在检测到触摸设备时显示，用于 **1 次实机内完成坐标校准**。
6. 证据快照：启动时写 `/cache/h7-bringup/oobe-snap-0.ppm`（splash），之后每进入一个新页写
   `oobe-snap-1..5.ppm`（欢迎/语言/网络/完成/进入桌面），最多 6 张；harness 采集
   `/cache/h7-bringup/` 即可拉回。kmsg 有 `[H7MLOG] oobe touch devs N` /
   `oobe page P` / `oobe enter desktop 1`。

## 4. 集成步骤（Lead，约 0.5 人天 + 1 次刷机）

1. 复制两个头文件到 boot-image 构建目录：
   ```bash
   cp work/oobe-ui/renderer/oobe_ui.h        work/boot-image/h7/
   cp work/oobe-ui/renderer/oobe_ui_assets.h work/boot-image/h7/
   ```
2. 用脚本（推荐）或手工给 `work/boot-image/h7/fb_screen.h` 打补丁：
   ```bash
   python3 work/oobe-ui/renderer/integration/patch_fb_screen.py \
     --base work/boot-image/h7/fb_screen.h --out work/boot-image/h7/fb_screen.h \
     --diff-out work/oobe-ui/renderer/integration/fb_screen_oobe.patch
   ```
   补丁只有 2 处（完整 diff 见 `integration/fb_screen_oobe.patch`）：
   - 在 `/* ---------------- main child ---------------- */` 之前插入
     `#include "oobe_ui.h"`（必须在 `fb_drm_commit2`/`fb_dump_ppm`/`fb_splash_*` 之后）；
   - 在 `fb_screen_child()` 的 `struct fb_ps ps` 初始化之后、原 `for (;;)` 之前插入：
     ```c
     if (use_drm && open_rd("/no-oobe") < 0) {
         fb_oobe_run(&drm, &s);   /* never returns: 3s splash + 4-page OOBE */
     }
     ```
     原日志循环保留为 fallback（也是 `/no-oobe` 时的行为）。
3. 按 Lead 现有流程重建 recovery_ramdisk 镜像（`build_h7_dsNN.sh` / harness-v2
   `build_probe_image.sh`；把两个头文件放在与 `fb_screen.h` 同目录即可，`#include "oobe_ui_assets.h"`
   相对解析）。**无需改动 H7 用户空间、B0 服务表或任何分区布局。**
4. 刷入/采集（示例）：
   ```powershell
   powershell -ExecutionPolicy Bypass -File work\flash-session\run_recovery_test.ps1 `
     -Image <新镜像绝对路径> -Tag oobe1
   powershell -ExecutionPolicy Bypass -File work\harness-v2\collect\collect_and_report.ps1 -Tag oobe1
   ```

## 5. 可调参数（都在 `oobe_ui_assets.h` / `oobe_ui.h` 顶部）

| 宏 | 默认 | 作用 |
|---|---|---|
| `OOBE_SPLASH_SECS` | 3 | splash 显示秒数（ds94 已验收 splash 是 10s，可改回 10，OOBE 相应延后） |
| `OOBE_AUTO_WELCOME_MS` | 4000 | 自动演示：欢迎页停留 |
| `OOBE_AUTO_LANG_STEP_MS` | 2000 | 自动演示：语言高亮切换间隔（中文/English） |
| `OOBE_AUTO_NET_STEP_MS` | 1200 | 自动演示：Wi-Fi 选项切换间隔 |
| `OOBE_AUTO_DONE_MS` | 5000 | 自动演示：完成页停留后循环回欢迎 |
| `OOBE_IDLE_RESUME_MS` | 15000 | 有触摸设备但长时间没点击时，恢复自动推进 |
| `OOBE_TOUCH_AUTO_SWAP` | 1 | 若触摸范围为横屏比例而面板是竖屏，自动交换 X/Y |
| `OOBE_TOUCH_INVERT_X/Y` | 0/0 | 触摸坐标翻转（按调试行校准后改，重编重刷一次） |
| `OOBE_DEBUG_TOUCH` | 1 | 底部触摸调试行开关 |
| `OOBE_SNAPSHOT_MAX` | 6 | `/cache/h7-bringup/oobe-snap-N.ppm` 上限 |

**触摸校准指引**：第一次实机若能看到 OOBE 但点击无反应/位置偏移：
- 看底部调试行是否出现：`touch devs=0` → 该镜像里 DBY 触摸驱动还没起来（自动演示仍可看完整流程）；
  `touch devs=1/2 raw=...,... map=...,...` → 有触摸事件，按 raw 与 map 关系设 `OOBE_TOUCH_INVERT_X/Y`，
  若 raw 比例像横屏而 map 明显交叉，设 `OOBE_TOUCH_AUTO_SWAP=0` 并手工 swap（或反之）。
  改宏后重建即可，无需其它逻辑改动。

## 6. 实机验证计划（1–2 次，Lead 执行）

### 测试 1（必做，1 次）——OOBE 上屏 + 自动演示 + 触摸可用性

期望证据：
| # | 证据 | 位置 |
|---|---|---|
| E1 | 开机 3s splash 后出现 OOBE 欢迎页（HUAWEI/HarmonyOS/中文"欢迎使用"/蓝色"开始设置"） | 目视/拍照 |
| E2 | 不触摸时约每 3–5s 自动翻页：欢迎→语言(中文/English 高亮切换)→网络(列表/跳过轮换)→完成→循环 | 目视；`oobe-snap-*.ppm` |
| E3 | `/cache/h7-bringup/oobe-snap-0..5.ppm` 共 6 张（splash/欢迎/语言/网络/完成/进入桌面） | harness 采集 `/cache/h7-bringup/` |
| E4 | 触摸屏（若驱动可用）：点击按钮/卡片会切换页面或高亮；底部出现 `touch devs=… raw=… map=…` 调试行 | 目视；kmsg `[H7MLOG] oobe touch devs N` |
| E5 | H7 init/param/B0 时间线不受影响（OOBE 只在 fb 子进程里），无提前复位，deadman 正常回 Android | kmsg + 刷机轮询 |
| E6 | 点击"进入桌面"出现演示 toast，kmsg `oobe enter desktop 1` | 目视；kmsg |

### 测试 2（可选，1 次）——触摸校准 / 细节调整

- 若测试 1 有触摸但坐标不对：按 §5 改 invert/swap（或 debug 行显示 devs=0 但预期有触摸→
  说明 recovery 内核没 probe 触摸驱动，记录该事实，auto 演示作为展示方案）。
- 若想复看 splash 10s + OOBE 节奏：改 `OOBE_SPLASH_SECS`/自动间隔后重刷。
- 验证 `/no-oobe` 回退：initramfs 里放空 `/no-oobe` 时回到原日志页（同一镜像即可测，无需重刷镜像逻辑）。

## 7. 离线验证结果（全部通过）

| # | 验证 | 结果 | 证据 |
|---|---|---|---|
| 1 | Host 自测（页面状态机 / 命中框 / 自动演示序列 / type-B 与 protocol-A 触摸解析 / 滑动不误触 / 坐标映射与翻转 / 资源 RLE 完整性） | **161 checks, 0 failures** | `verification/host-selftest.txt` |
| 2 | 预览渲染（9 张页面/状态 + contact sheet） | 与 C 代码同源（host harness 就是设备端同一份 `.h`） | `previews/` |
| 3 | 集成编译（当前 boot-image `h7_preinit_v91.c` + 2 处补丁，真实 aarch64 freestanding 构建） | **PASS**，无 INTERP/NEEDED；字符串 `/no-oobe`、`oobe-snap-`、`oobe touch devs` 等齐全；init 311,440 → 1,250,272 B（+~939 KB，recovery_ramdisk 36 MiB 余量足够） | `verification/integration-compile.txt` |
| 4 | 补丁可复现 | `integration/fb_screen_oobe.patch`（2 hunks） | 同目录 |

复跑：
```bash
bash work/oobe-ui/renderer/scripts/verify_oobe.sh   # 全量：host 自测 + 预览 + 集成编译
# 只重生成素材/预览：
python3 work/oobe-ui/renderer/tools/gen_oobe_assets.py
```

## 8. 风险、边界与回退

| 风险 | 影响 | 缓解 |
|---|---|---|
| DBY 触摸驱动在 recovery 阶段未 probe（模块晚加载/不支持） | 不能交互 | 自动演示保证 4 页全部可见；每 5s 重新扫描；把"devs=0"作为测试结论记录 |
| 触摸坐标方向/缩放不对 | 点击错位 | 底部调试行 + `OOBE_TOUCH_INVERT_X/Y`/`AUTO_SWAP` 宏，1 次重刷校准 |
| OOBE 取代启动日志页 | 前 10–20s 看不到日志 | kmsg 仍有全部日志；需要日志排障时用 `/no-oobe` 构建或改 `OOBE_SPLASH_SECS` |
| init ELF +0.94 MB | 体积/加载 | recovery_ramdisk 分区 36 MiB，当前镜像余量 >30 MB；无风险 |
| 真实 Wi-Fi/语言列表是模拟数据 | 页面"不真实" | 页面已标注"演示列表"；真实扫描/语言包需 H7 连接服务，不在本任务范围 |
| H7 render_service 将来接管 DRM | 可能抢 master | 现存问题（与 splash/日志页相同）；届时用 `/no-oobe`/`/no-fb` 或让 OOBE 在 render 起来前退出 |
| 素材/商标来自供体 | 仅本机验证 | 对外发布需替换为自制/纯文字资产（`tools/gen_oobe_assets.py` 里删对应 sprite 即可） |

## 9. 与 task-22（O1 流程研究）的对齐

`work/oobe-ui/OOBE-FLOW.md`（task-22）从 H7 `HwStartupGuide` HAP 反推出真实页面流：
`welcome → language_select → region_select → quick_setup → basic_service_statement → … →
setting_up → 进入桌面`；视觉规格：主色 **`#0A59F7`**、主按钮 **800×112px**、卡片 720×160、
标题 46fp≈92px、字体 HarmonyOS Sans / HarmonyOS Sans SC、背景浅蓝球体
（H7 真实是浅底深字）。本任务的 4 页是其中主干子集：欢迎(welcome)、语言(language_select)、
网络(wlan，H7 是设置扩展页)、完成(进入桌面)。按 Lead 本轮要求的"H7 深色/蓝色强调风格"，
本实现采用深色背景 + `#0A59F7` 主色 + H7 球体光影背景；若要切回 H7 真实浅色风格，
只需在 `tools/gen_oobe_assets.py` 把背景亮度/文字色/卡片色换成 task-22
`assets/mocks/oobe-mock-0*.png` 的浅色方案并重生成（C 代码无需改）。

## 10. 已交付文件

```
oobe_ui.h / oobe_ui_assets.h    可直接编入 preinit 的渲染器 + 生成资源（核心交付物）
oobe_ui.c                       host harness（预览渲染 + 161 项自测，设备端同一份 .h）
tools/gen_oobe_assets.py        素材→排版→RLE→C 头 生成器（可复跑）
tools/font8x16.h                预览用的 preinit 点阵字体（复制自 boot-image，仅 host）
integration/patch_fb_screen.py  fb_screen.h 2 处补丁注入器（可复跑）
integration/fb_screen_oobe.patch 生成的 unified diff（供 Lead 审阅）
previews/oobe-*.png             9 张页面/状态预览 + contact sheet
verification/                   host 自测、集成编译日志、SUMMARY、哈希
scripts/                        extract_oobe_frames.sh / verify_oobe.sh / compile_integration_test.sh
assets/                         背景、逐 sprite PNG、asset-stats.txt（H7 素材加工产物）
```
