# OOBE assets 目录说明

HM7 OOBE（`com.huawei.hmos.hwstartupguide` v7.0.0.145，HAP sha256 `32e3e0a8...`）提取素材。
完整文件清单/哈希/尺寸见 **`MANIFEST.md`**；来源与复跑命令见上级 **`../SOURCES.md`**；页面流与布局规格见 **`../OOBE-FLOW.md`**。

## 给自绘 OOBE 的最小集合（首版 5 屏）

| 用途 | 文件 |
|---|---|
| 背景（浅蓝球体，1600×2560） | `images/canvas/oobe-ball-bg.png` |
| 欢迎页背景 | `images/canvas/oobe-welcome-bg-two-b.png`（或 `-one`/`-two-a`/`-two-c`） |
| 进入桌面背景 | `images/canvas/oobe-enter-home-b.png` |
| HarmonyOS / HUAWEI logo | `images/canvas/oobe-logo-harmonyos.png` / `oobe-logo-huawei.png` |
| 主按钮（800×112，蓝） | `images/canvas/oobe-btn-primary-800x112.png` |
| 次按钮/透明按钮 | `images/canvas/oobe-btn-secondary-800x112.png` |
| 列表卡片（720×160） | `images/canvas/oobe-card-language-720x160.png` |
| 通用图标（含 @4x） | `images/png/` 与 `images/png-4x/`（back/close/arrow/fingerprint/font±/region/…） |
| 预渲染文案（EN/ZH） | `text/en/`、`text/zh/`（`text-<lang>-<slug>@{1x,2x}.png`） |
| 字体（可选 TTF 渲染） | `fonts/HarmonyOS_Sans.ttf`（英文）、`fonts/README.md`（中文 SC 路径/哈希） |
| 布局基线（可直接抄坐标） | `mocks/oobe-mock-01-welcome-1600x2560.png` … `-05-settingup-1600x2560.png` |

## 目录

| 目录 | 内容 | 说明 |
|---|---|---|
| `images/original/` | 35 个原始 png/jpg/svg | HAP `resources/base/media/` + 隐私 HTML 图标 |
| `images/png/` | 31 个 SVG→PNG | ffmpeg/librsvg 转换（24px 原尺寸） |
| `images/png-4x/` | 9 个图标 @4x | 96–192px，1600×2560 布局用 |
| `images/canvas/` | 1600×2560 画布素材 | 背景帧（cover 缩放到 1600×2560）、logo、按钮、卡片、参考复合页 |
| `images/lottie/` | 9 张 Lottie 内嵌 PNG | language_animation(5)/quick_setup_animate(3)/set_language_pc(1) |
| `frames/` | 34 帧 | 8 个视频 × {0.2s,1s,2s,3s,last}；portrait 1080×2340 / landscape 2560×1440 |
| `videos/` | 8 个 mp4 | `ball_bg`、`welcome_one/two`、`enter_home`（portrait + landscape） |
| `mocks/` | 5 张 1600×2560 自绘页 | 英文文案 + H7 字体，浅背景深字；坐标即目标像素 |
| `text/en/`、`text/zh/` | 预渲染文案 PNG | 各 20 / 18 条 × 1x/2x；白字透明底 |
| `fonts/` | HarmonyOS Sans 子集 + 全字体清单 + 许可说明 | 中文 SC/TC 未复制（见 README，20MB/10MB） |
| `configs/` | 真实配置 JSON | `page_configs.json`（页面顺序/外部 ability）、`media_configs.json`、`privacy_statement.json`、`basic/enhance_service_statements.json`、Lottie JSON、隐私路由配置等 |
| `legal/` | 隐私声明/版权 HTML | en-Latn-US、zh-Hans（完整协议文本，可做“条款详情”页） |
| `specs/` | 规格数据 | `palette.txt`（#0A59F7 等 19 色）、`sizes.txt`（vp/fp 池）、`resource-values.json`、`lottie-specs.json` |
| `strings/` | 文案 | `ui-strings-zh-hans.txt`、`ui-strings-en-curated.txt`、`key-value-map.tsv`、`ui-strings-ja.txt`（分离残留） |
| `reference/` | H7 启动动画素材 | `splash-h7-1600x2560.png`、`h7-boot-final-card.png`、`h7-huawei-wordmark.png`、`fig_logo_*.png`（来自 work/graphics-line/software-fallback，仅参考） |

## 命名规范

- 画布素材：`oobe-<page>-<element>.png`（1600×2560 或元素尺寸）
- 视频帧：`<video>-t<秒>.png` / `<video>-last.png`（原始分辨率）；画布版在 `images/canvas/oobe-*.png`
- 图标：原名（如 `ic_back.png`）；@4x：`<name>@4x.png`
- 文案：`text-<en|zh>-<slug>@<1x|2x>.png`
- mock：`oobe-mock-<序号>-<page>-1600x2560.png`

## 备注

- 素材来自 HM7 donor（WKI-W10）的 OOBE HAP 与系统 OOBE 视频配置；**华为专有内容，仅供本项目内部研究/移植，禁止公开再分发**。
- `extract/HwStartupGuide/full/` 是 HAP 解包副本（可再抽取），不在 `assets/` 内，不参与 manifest。
- Lottie 只解出内嵌位图 + 头部规格；未渲染 Lottie 动画（无 lottie 运行器）；真实设备上 OOBE 用 ArkUI 播放。
- 视频/帧可作 v2 动态背景；首版建议静态帧（DRM 渲染器实现简单）。
