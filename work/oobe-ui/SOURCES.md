# SOURCES（提取来源、命令与哈希）

- 任务：task-22（O1：H7 真实 OOBE/Setup Wizard 资源与页面流提取）
- 只读离线：**未碰实机、未修改 boot-image**；所有写入均在本目录 `work/oobe-ui/`。
- 工具（WSL Ubuntu，root）：Python 3.14.4 + Pillow、ffmpeg/ffprobe 8.0.1（带 **librsvg** SVG 解码器）、unzip。

## 1. 来源

| 来源 | 路径 | 说明 |
|---|---|---|
| OOBE 应用 HAP | `/var/tmp/w10sys/system/app/HwStartupGuide/HwStartupGuide.hap` | HM7 donor（WKI-W10）；**sha256 `32e3e0a8a4b48ba9b921de2b22efebf89e88cbc69de716772f4ab4ef35b277c8`**，6,757,668 B |
| OOBE 视频（系统 variant） | `/var/tmp/w10sys/system/variant/tablet/base/etc/oobe/resource/video/*.mp4` + `media_configs.json` | 横屏 2560×1440@60fps 版 |
| OOBE 视频（HAP rawfile） | `extract/HwStartupGuide/full/resources/rawfile/*.mp4` | 竖屏 1080×2340@60fps 版 |
| 系统字体 | `/var/tmp/w10sys/system/fonts/HarmonyOS_Sans*.ttf`、`HarmonyOS_Sans_SC.ttf`、`HarmonyOS_Sans_TC.ttf`、`HYQiHeiL3*.ttf` 等 | OOBE 使用系统字体栈（HAP 内无字体文件） |
| 环境参考（H7 启动动画素材） | `work/graphics-line/software-fallback/assets/`（并行线产物） | `h7-huawei-wordmark.png`、`fig_logo_*.png`、`splash-h7-1600x2560.png` 等拷入 `assets/reference/` 作参考 |

### 关键哈希（完整见 `raw/sources-hashes.txt`）

| 文件 | sha256 |
|---|---|
| `HwStartupGuide.hap` | `32e3e0a8a4b48ba9b921de2b22efebf89e88cbc69de716772f4ab4ef35b277c8` |
| `page_configs.json` | `b426227e528a71adc29c2fa2d8bfe9ce24cf87d27b555835724074f5a009bd48` |
| `media_configs.json` | `e8a5a96e5e9bf68ceb235422326cc17429a4a5dc44584ab1b6af3136477674bd` |
| `privacy_statement.json` | `52c334a588b86b74294992fad42b00f4f612f53777dd9b18087c917e7232bbe9` |
| `basic_service_statements.json` | `8dc6dc6cb6cfb57d08ed96a4ab1228b43368d30d729cb0b23cd719ad3d08ab92` |
| `enhance_service_statements.json` | `75cd496e99692a4b8835daa8e6c8155dc93e3c13d22e6ac945358d6314056124` |
| `quick_setup_animate_pad.json` | `9c1c0043ff20c919bf45ffab676ac5b1dbad7c83c2f9d42a1b64fff2ff6c8027` |
| `language_animation.json` | `7bc5bec0b3384c8a1364d9ce7f8494b0e7c38e8067940654761ca43a4e392431` |
| `ball_bg_land.mp4`（variant） | `ae0662d081b240d2ab3ba2f4060b748ffb5ad76499e9eb49e217673079a7d243` |
| `enter_home_land.mp4`（variant） | `db07919155aa5bdbf5ed0f3c8ee00f372e5e3d38d1d5978d854d994412bf0ba9` |
| `welcome_land_one.mp4`（variant） | `9761274461b8ea33e5e0a097d1f2f0e20e08873c7582783fd16d226281b1098b` |
| `welcome_land_two.mp4`（variant） | `a5fb43b7949352a96d0943b126aafbb125779d4f9985e17481a21541a3f951b8` |
| `ball_bg_port.mp4`（HAP） | `a25891777b8c808220afeb8bac746c0052d0344b3751bc0f3865b44d1eb7722d` |
| `enter_home_port.mp4`（HAP） | `0907aea31b26d19fda94a31e7bc2f70a18b7064081a7a9eca2a70c7bd5553883` |
| `welcome_port_one.mp4`（HAP） | `e210ec484c3f507244479d0af1302cb274df1e43d22657035961d7db1fddd549` |
| `welcome_port_two.mp4`（HAP） | `baf6fcbd723079a8a0b8a288ec8a4eae124e2912534c22ac413726a6350dc30d` |
| `HarmonyOS_Sans.ttf` | `72d5adb60242fae60686ca94c27e10b89cb7ed2008531390d3f22ac61ad64593` |
| `HarmonyOS_Sans_SC.ttf` | `8978e05044e7089ad6a9de38c505c8148305607983487435a916d2610700a7ca` |

## 2. 提取方法（可复跑）

> 所有脚本在 `work/oobe-ui/tools/`；在 WSL 里 `bash tools/<script>.sh` 执行（只读 donor）。

| 步骤 | 脚本 | 作用 |
|---|---|---|
| 1 | `tools/find_oobe.sh` | 在 donor `system/app` 里按 setup/oobe/provision/startup 定位候选应用 |
| 2 | `tools/extract_oobe.sh` | 对 HwStartupGuide/AdminProvisioning/MyHuaweiHmos 列目录、钉 HAP sha256、解 `module.json`/`pack.info` |
| 3 | `tools/unpack_hap.sh` | 完整解包 HAP 到 `extract/HwStartupGuide/full/`；列 pages/profile/media/rawfolder |
| 4 | `tools/scan_apps.sh` | 全系统 app HAP 的 module.json 扫描（bundle/main/pages/abilities/extensions）；定位 OOBE 相关扩展（OobeService、Oobe*Ability 等） |
| 5 | `tools/deep_extract.sh` | 系统 `variant/tablet/base/etc/oobe` 视频配置、`resources.index` 字符串池、模块前缀、图片尺寸 |
| 6 | `tools/build_assets.sh` | ffprobe 视频规格；ffmpeg 抽帧（0.2/1/2/3s+last）；复制原始图片/SVG；**ffmpeg+librsvg 把 31 个 SVG 转 PNG**；复制视频/配置/legal；抽英文串；CJK 串扫描；复制 splash 参考；帧主色采样 |
| 7 | `tools/finalize_assets.sh` | zh/ja 分离尝试、颜色/尺寸值池提取、字体清单、**1600×2560 画布素材**（封面/logo/按钮/卡片/参考页）、manifest |
| 8 | `tools/curate.sh` | 字体清洗（仅保留 HarmonyOS Sans 系）、zh-Hans 精筛、key-value 邻接映射、Lottie 头信息、manifest |
| 9 | `tools/extras.sh` | 从 Lottie JSON 解 base64 内嵌 PNG（9 张）、生成 5 张页面 mock、manifest |
| 10 | `tools/text_assets.sh` | 精筛 EN/ZH 文案、用 H7 字体渲染 `text-*.png`（1x/2x）、manifest |
| 11 | `tools/make_mocks2.py` + `tools/manifest.py` + `tools/hashes.sh` | 最终 mock（自适应深浅背景）、最终 manifest、来源哈希 |
| 辅助 | `tools/neighborhood.py` / `tools/dbg_mocks.py` / `tools/tool_check.sh` / `tools/tools2.sh` / `tools/patch_mocks.py` | 资源键邻域分析、颜色调试、工具能力检查、脚本修补 |

### 关键手工步骤复述
```bash
# 1) 解包 HAP
unzip -o /var/tmp/w10sys/system/app/HwStartupGuide/HwStartupGuide.hap -d extract/HwStartupGuide/full
# 2) 页面/媒体/隐私配置（rawfile JSON 直接可读）
ls extract/HwStartupGuide/full/resources/rawfile/*.json
# 3) resources.index 字符串池（键 + 多语言值 + 颜色/尺寸字面值）
strings -n 2 extract/HwStartupGuide/full/resources.index > raw/resources-index-strings.txt
# 4) 视频抽帧
ffmpeg -ss 2.0 -i welcome_port_two.mp4 -frames:v 1 frames/welcome_port_two-t2.0.png
# 5) SVG→PNG（利用 ffmpeg 的 librsvg 解码器；无需 cairosvg）
ffmpeg -i resources/base/media/hos_logotype_dark.svg -frames:v 1 image.png
# 6) Lottie 内嵌图
python3 - <<'PY'
import json,base64,re
d=json.load(open('resources/rawfile/language_animation.json'))
for i,a in enumerate(d.get('assets',[])):
    m=re.match(r'data:image/png;base64,(.*)',a.get('p',''),re.S)
    if m: open(f'asset{i}.png','wb').write(base64.b64decode(m.group(1)))
PY
```

## 3. 目录布局

```
work/oobe-ui/
├── OOBE-FLOW.md          <- 页面流 + 布局/配色/字号规格（主交付）
├── SOURCES.md            <- 本文件
├── assets/
│   ├── MANIFEST.md       <- 每个文件的 sha256/字节/尺寸（最终清单）
│   ├── images/original/  <- 原始 png/jpg/svg（35 个，含 media + 隐私 html logo）
│   ├── images/png/       <- SVG 转 PNG（31 个，librsvg）
│   ├── images/png-4x/    <- 24px 图标的 @4x（96px，方便 1600×2560 布局）
│   ├── images/canvas/    <- 1600×2560 画布素材（背景帧、logo、按钮/卡片、参考复合页）
│   ├── images/lottie/    <- Lottie 内嵌 PNG（9 张）
│   ├── frames/           <- 各 OOBE 视频抽帧（34 张，1080×2340 / 2560×1440）
│   ├── videos/           <- 8 个 OOBE 视频（portrait + landscape）
│   ├── mocks/            <- 5 张 1600×2560 自绘页面 mock（可直接抄坐标）
│   ├── text/en|zh/       <- 预渲染文案 PNG（1x/2x，避免 preinit 字体引擎）
│   ├── fonts/            <- HarmonyOS Sans 子集 + 系统字体全清单 + 许可说明
│   ├── configs/          <- 真实配置 JSON（page/media/privacy/basic/enhance/Lottie 等）
│   ├── legal/            <- 隐私声明/版权 HTML（en-Latn-US + zh-Hans）
│   ├── specs/            <- palette.txt / sizes.txt / resource-values.json / lottie-specs.json
│   ├── strings/          <- ui-strings-zh-hans.txt / ui-strings-en-curated.txt / key-value-map.tsv / ui-strings-ja.txt
│   └── reference/        <- H7 启动动画参考素材（splash/wordmark/fig logo，来自并行线）
├── extract/HwStartupGuide/full/  <- HAP 完整解包（再提取用）
├── raw/                  <- 字符串池 dump、日志、来源哈希、帧主色、邻域分析
└── tools/                <- 可复跑脚本（见 §2）
```

## 4. 方法学与限制（诚实声明）

1. **多语言串**：`resources.index` 的字符串池把 key、默认英文值、以及多语言值混在一个池子里；我们通过
   “key 邻接 + 句面特征”提取英文，通过 CJK 正则 + 简体/日文特征筛选中文（`ui-strings-zh-hans.txt` 中仍可能残留少量
   日文/繁体条目；`ui-strings-ja.txt` 是分离出的疑似日文池）。**key→value 精确映射未做二进制级 index 解析**，
   因此 `key-value-map.tsv` 仅供参考；页面流/布局结论以 `page_configs.json` + 模块名 + 真实视频/动画配置为准。
2. **颜色/尺寸值**：`resources.index` 里存在 `#RRGGBB(AA)` 与 `NNvp/NNfp/百分比` 字面值（`assets/specs/`），
   但**没有把它们与 resource 键一一解码绑定**（需要 restool/OH resource index 解析器）；OOBE-FLOW 中的用途是
   按命名/数值档位推断，标注为“推测”。
3. **布局**：真实 ArkTS 页面布局常量在 `ets/modules.abc`（编译字节码）中，本任务未反编译；OOBE-FLOW 的页面布局
   基于真实视频/动画/图标尺寸 + 从资源池提取的 vp/fp 档位 + mock 实测坐标，属于“高可信参考”，非逐像素还原。
4. **字体**：HAP 不带字体，运行时用系统 HarmonyOS Sans 栈；本目录仅复制 Regular/Condensed/Italic/Digit，
   SC/TC/HYQiHei/HMSymbol 未复制（体积大，路径与哈希见 `assets/fonts/README.md`）。
5. **许可**：HwStartupGuide/HarmonyOS 素材与字体是华为专有内容，仅供本移植项目内部研究/适配使用，**不要公开再分发**。
6. 所有提取均为只读；`extract/` 下是 HAP 解包副本（6.7MB HAP → 约 16MB 解包），未修改原文件。
