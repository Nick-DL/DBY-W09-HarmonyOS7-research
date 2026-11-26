# HMOS7 OOBE / Setup Wizard 页面流与布局规格（O1）

- 任务：task-22（O1）
- 来源：H7 donor（WKI-W10, HarmonyOS 7）`/var/tmp/w10sys/system/app/HwStartupGuide/HwStartupGuide.hap`
  - sha256 `32e3e0a8a4b48ba9b921de2b22efebf89e88cbc69de716772f4ab4ef35b277c8`
  - bundle **`com.huawei.hmos.hwstartupguide`**，versionName **7.0.0.145**（versionCode 700000145）
  - entry ability **`com.huawei.hmos.hwstartupguide.MainAbility`**（`./ets/ability/GuideHomeAbility.ets`）
  - `mainElement` = 同上；`pages` = `$profile:main_pages` → `resources/base/profile/main_pages.json`：
    `{"src":["pages/Page","pages/RebootNoticePage"]}`
  - deviceTypes：`phone`/`tablet`；HAP 无 extensionAbilities
- 素材/配置全部在本目录 `assets/`；精确哈希见 `assets/MANIFEST.md` 与 `SOURCES.md`。

## 1. OOBE 页面体系（从 HAP 反推）

### 1.1 页面模块（`ets/modules.abc` 里的 18 个 hwstartupguide 子模块）

```
phone_hwstartupguide@hwstartupguide.welcome
phone_hwstartupguide@hwstartupguide.languageselect
phone_hwstartupguide@hwstartupguide.regionselect
phone_hwstartupguide@hwstartupguide.quicksetup
phone_hwstartupguide@hwstartupguide.basicservice
phone_hwstartupguide@hwstartupguide.enhanceservice
phone_hwstartupguide@hwstartupguide.experience
phone_hwstartupguide@hwstartupguide.deviceactivation
phone_hwstartupguide@hwstartupguide.parentcontrol
phone_hwstartupguide@hwstartupguide.recoverykey
phone_hwstartupguide@hwstartupguide.subuserservice
phone_hwstartupguide@hwstartupguide.oobelocaluser
phone_hwstartupguide@hwstartupguide.activationlockfail
phone_hwstartupguide@hwstartupguide.otaforceupgrade
phone_hwstartupguide@hwstartupguide.otaservice
phone_hwstartupguide@hwstartupguide.upgradeguide
phone_hwstartupguide@hwstartupguide.retail
phone_hwstartupguide@hwstartupguide.tipsinnerfilm
```
另有 `hwstartupguide.common`（`PageComponent/HeadComponent/FooterComponent/CardComponent/GridLayoutComp/
EnterHomeComponent/ExperiencePageComponent/OuterPageComponent/LottieComponent/RichTextComp/TitleBar` 等通用组件）
与 `hwstartupguide.basicservice`、`hwstartupguide.activationlockfail` 的同名组件/控制器目录。
→ 真实 OOBE 是 **单 Ability + 多页面模块**，不是多个 HAP；页面切换由 ArkTS 代码 + `page_configs.json` 动态控制。

### 1.2 页面顺序（`resources/rawfile/page_configs.json`，index 为排序键）

| index | key | type | 目标（bundle / ability） | 说明 |
|---|---|---|---|---|
| 0 | `sub_user` | 0 | 内部页面 | 子用户（可选） |
| 1 | `welcome` | 0 | 内部页面 | 欢迎页（视频背景） |
| 10 | `language_select` | 0 | 内部页面 | 选择语言 |
| 20 | `region_select` | 0 | 内部页面 | 选择地区 |
| 30 | `quick_setup` | 0 | 内部页面 | 快速设置（WLAN/网络/数据导入入口） |
| 31 | `ring` | 1 | `com.huawei.hmos.superdevice` / `HarmonyAbility`（UIExtension） | 超级设备/多设备协同（条件出现） |
| 32 | `set_language` | 0 | 内部页面 | 语言确认/下载语言包 |
| 33 | `verify_pass_word` | 1 | `com.huawei.hmos.dataclone` / `VerficationPassWordAbility` | 数据克隆密码（条件出现） |
| 38 | `edu_space_loading` | 0 | 内部页面 | 教育空间加载（条件出现） |
| 39 | `loading` | 0 | 内部页面 | 通用加载 |
| 40 | `basic_service_statement` | 0 | 内部页面 | 基本服务声明/隐私协议 |
| 41 | `setting_up` | 0 | 内部页面 | 系统设置中（转圈/进度） |
| 60 | `edm` | 1 | `com.huawei.hmsapp.adminprovisioning` / `MDMUIExtensionAbility` | 企业 EDM（条件出现） |
| 65 | `data_privacy` | 1 | `com.huawei.hmos.security.privacycenter` / `DataPrivacyOobeAbility` | 数据隐私中心（add） |
| 70 | `wlan` | 1 | `com.huawei.hmos.settings` / `OobeWifiSettingsExtensionAbility` | WLAN 设置扩展 |
| 75 | `sim` | 1 | `com.huawei.hmos.simcardmanagement` / `AddEsimAbility` | eSIM（条件出现） |
| 80 | `activation_lock` | 1 | `com.huawei.hmos.findservice` / `FindServiceOOBEActivationLock` | 激活锁 |
| 82 | `activation_lock_fail` | 0 | 内部页面 | 激活锁失败页 |
| 86 | `edm_provisioning` | 1 | `com.huawei.hmsapp.adminprovisioning` / `OnlineProvisionAbility` | 企业配置（条件出现） |
| 88 | `force_upgrade` | 1 | `com.huawei.hmos.ouc` / `StartupForceAbility` | 强制升级（条件出现） |
| 90 | `device_protection_statement` | 1 | `com.huawei.hmos.useriam.idmwidget` / `EnrollUIAbility` | 设备保护/生物识别（add） |
| 95 | `parent_protection` | 1 | `com.huawei.hmos.parentcontrol` / `ParentProtectionVerifyAbility` | 家长保护 |
| 98 | `recover_key` | 1 | `com.huawei.fileencryptionmanage` / `RecoveryKeyAbility` | 文件加密恢复密钥 |
| 100 | `account_login` | 1 | `com.huawei.hms.huaweiid` / `AccountUIExtensionAbility` | 华为账号登录（add） |
| 102 | `clouddrive` | 1 | `com.huawei.hmos.clouddrive` / `CloudDriveOOBEExtension` | 云空间 |
| 105 | `recovery_key_cloud` | 1 | `com.huawei.fileencryptionmanage` / `RecoveryKeyCloudAbility` | 云恢复密钥 |
| 106 | `wallet` | 1 | `com.huawei.hmos.wallet` / `OobeUIExtensionAbility` | 钱包 |
| 108 | `location_service` | 1 | `com.huawei.hmos.location` / `LocationStatementAbility` | 位置服务声明 |
| 110 | `enhanced_service_statement` | 0 | 内部页面 | 增强服务声明（勾选列表） |
| 115 | `v_assistant` | 1 | `com.huawei.hmos.vassistant` / `SettingExtAbility` | 小艺（add） |
| 120 | `data_import_ability` | 1 | `com.huawei.hmos.dataclone` / `DataImportExtensionAbility` | 数据导入（条件出现） |
| 1000 | `service_changed_statement` | 0 | 内部页面 | 服务变更声明（条件出现） |
| 1010 | `upgrade_guide` | 0 | 内部页面 | 升级引导 |
| 1013 | `vassistant_notify` | 0 | 内部页面 | 小艺通知卡 |
| 1030 | `luoshu` | 1 | `com.ohos.sceneboard` / `LuoShuUpgradeUIExtAbility` | 洛书（桌面升级，条件出现） |
| 1040 | `experience` | 0 | 内部页面 | 体验改进页 |

> 结论：**出厂首启的主干** = `welcome → language_select → region_select → quick_setup →
> basic_service_statement → enhanced_service_statement → setting_up → (experience) → 进入桌面`；
> 条件页（激活锁、EDM、升级、家长保护、账号、钱包、云空间、数据导入、小艺等）按 SIM/网络/地区/企业配置插入。

### 1.3 媒体与动画配置（`resources/rawfile/media_configs.json` 等）

| key | portrait (1080×2340, 60fps) | landscape (2560×1440, 60fps) | 用途 |
|---|---|---|---|
| `background` / `ball_bg` | `ball_bg_port.mp4` (5.0s) | `ball_bg_land.mp4` (5.0s) | 各内页背景（浅蓝球体渐变动画） |
| `firstWelcomeOne` | `welcome_port_one.mp4` (1.0s) | `welcome_land_one.mp4` (1.0s) | 欢迎页第一段 |
| `firstWelcomeTwo` | `welcome_port_two.mp4` (6.0s) | `welcome_land_two.mp4` (6.0s) | 欢迎页第二段 |
| `enterHome` | `enter_home_port.mp4` (4.33s) | `enter_home_land.mp4` (4.65s) | 进入桌面前动画 |

系统 variant 里还放了一份横屏视频：
`/system/variant/tablet/base/etc/oobe/resource/video/{ball_bg_land,enter_home_land,welcome_land_one,welcome_land_two}.mp4`
（与 HAP 横屏版一致；本目录已 copy 并做 sha256）。

Lottie 动画（HAP rawfile，本目录 `assets/configs/` + 抽出的内嵌 PNG `assets/images/lottie/`）：

| 文件 | canvas | fps | 帧范围 | 用途 |
|---|---|---|---|---|
| `language_animation.json` | 1200×320 | 30 | 0–475 | 语言列表/选中动画（内嵌 5 张 PNG） |
| `quick_setup_animate_pad.json` | **950×950** | 60 | 60–345 | 平板快速设置主插画（内嵌 1 张大图，92 KB） |
| `quick_setup_animate.json` / `_pc` | 850×850 / 1100×800 | 60 | 60–345 | 手机/PC 版 |
| `set_language_animage.json` | 48×48 | 60 | 0–1261 | 语言小图标（loading/切换） |
| `set_language_animage_pc.json` | 950×950 | 60 | 60–345 | PC 语言页插画 |
| `setting_up_system_animage.json` | 48×48 | 60 | 0–33 | “设置中”转圈图标 |
| `connecting_to_network_animage.json` | 120×120 | 60 | 0–60 | 连接网络转圈 |

### 1.4 图标 / Logo / 背景

| 资源 | 尺寸 | 用途 |
|---|---|---|
| `hos_logotype_dark.svg` → `oobe-logo-harmonyos.png` | 759×139 (SVG) | HarmonyOS 文字 logo（暗色版） |
| `h7-huawei-wordmark.png`（来自 H7 启动动画，参考线提供） | 700×141 | HUAWEI 文字 logo（备用/浅色背景） |
| `app_icon.png` | 114×114 | HwStartupGuide 应用图标（设置里可见） |
| `background.png` | 288×288 | 启动窗口背景（小图，拉伸） |
| `outer_screen_background.jpg` | 1800×1800 | 折叠屏外屏背景 |
| `ic_back/ic_circle_back/ic_close/ic_public_arrow_right/ic_fingerprint/ic_font_size_add/ic_font_size_minuses/icon_select_region/icon_basic_and_term` | 24×24 (SVG) | 通用控件图标（已转 PNG，另有 @4x） |
| `warn_tips_icon*.svg`（12 个） | 24×24 | 重启/异常提示图标 |
| `vassistant_notify_sc.png` | 533×533 | 小艺通知卡插画 |
| `resources/rawfile/html/endUserSoftwareLicense/...` | — | 隐私声明/版权页 HTML（en/zh/ug/zh_HK/zh_TW），本目录 `assets/legal/` 只取了 en + zh-Hans |

## 2. 视觉规格（从资源值 + 视频帧反推）

### 2.1 配色（从 `resources.index` 提取到的十六进制值，全部在 `assets/specs/palette.txt`）

| 色值 | 推测用途 |
|---|---|
| **`#0A59F7`** | HarmonyOS 主色（按钮/选中态/链接） |
| `#4D0A59F7` | 主色 30% 透明（按压/高亮） |
| `#FFFFFF` / `#E5FFFFFF` | 文字/卡片高亮 |
| `#4DFFFFFF`、`#7FFFFFFF`、`#99FFFFFF` | 白色半透明层（玻璃卡片/蒙层，按 alpha 30%/50%/60%） |
| `#FFE5E5F1`、`#00E5E5F1` | 浅紫灰底色/渐变端点（OOBE 背景主色系） |
| `#FF666666` | 次级文字（灰） |
| `#F1F3F5` | 浅灰背景/分割 |
| `#0D000000`、`#0D000000` 级别 | 极淡黑色阴影（5%） |
| `#99D8D8D8` | 浅灰描边 |

> 实测 `ball_bg` 背景帧是 **浅蓝-白渐变**（亮度≈225/255）→ 真实 OOBE 正文用**深色文字**（约 `#000000`/`#666666`），
> 卡片为白色/半透明白；主按钮 `#0A59F7` 白字。`assets/colors-sampled.json` 有 34 帧的逐帧主色。

### 2.2 字号（fp，资源名 `font_10 ... font_50`；`assets/specs/sizes.txt` 为全部字面值）

| 场景 | 字号 |
|---|---|
| 大标题（欢迎/选择语言） | **46fp**（资源 `font_46`/`head_font_24` 变体；部分页 36fp） |
| 页面标题 | 36fp / 28fp |
| 副标题/说明 | 20fp / 18fp |
| 列表项 | 16fp / 18fp |
| 按钮文字 | 22fp（`button` 样式） |
| 小字/提示 | 14fp / 12fp |
| 字体 | H7 `HarmonyOS Sans`（Regular 342 KB、Condensed、Italic、Digit；中文用 `HarmonyOS_Sans_SC.ttf`） |

> 换算：DBY 1600×2560 面板若按 **2.0 密度**（2560×1600 横屏 = 1280×800vp）→ **1vp = 2px**：46fp≈92px、36fp≈72px、
> 22fp≈44px、20fp≈40px、16fp≈32px、14fp≈28px。

### 2.3 尺寸/间距（从资源值提取的 vp 池；`assets/specs/sizes.txt`）

| 值 | 用途推测 |
|---|---|
| `28vp` / `borderRadius_28` | 列表卡片/按钮圆角（=56px @2x） |
| `56vp` / `height_56` | 主按钮高度（=112px @2x） |
| `400vp` / `custom_button_width` | 主按钮宽度（=800px @2x） |
| `40vp` / `20vp` / `16vp` / `12vp` / `8vp` | 页面左右边距、元素间距序列 |
| `128vp` / `140vp` / `180vp` / `216vp` / `240vp` / `264vp` / `328vp` / `400vp` | 头部/标题/插画/底栏高度档位 |
| `592vp` / `624vp` / `680vp` | 内容区高度档位（平板布局） |
| `17.5vp` / `21.5vp` | 细分割/特殊间距 |
| `7%` | 百分比布局（可能用于插画/列表高度） |

### 2.4 页面布局规格（1600×2560 竖屏，@2x：1vp=2px；数值来自资源 + 5 张 mock 实测坐标）

**全局**：
- 内容安全边距：左右 **40vp（80px）**；主按钮距底部 **48vp（96px）**（mock 中按钮 top=H-330px≈距底 165vp，可按实际调整）。
- 背景：全屏 `ball_bg` 视频/首帧（浅蓝白渐变）；标题区 y≈200–360px；列表区 y≈480–1600px；按钮区底部。
- 标题：46fp≈92px 深色；副标题 20fp≈40px `#666666`；段落行高 1.4。
- 列表卡片：宽 720px（360vp），高 160px（80vp），圆角 56px（28vp），白底/浅描边；选中态右侧蓝点/蓝描边。
- 主按钮：800×112px（400×56vp），圆角 56px，填充 `#0A59F7`，白字 44px（22fp），水平居中。

| 页面 | 背景 | 标题（y≈） | 关键元素（y≈） | 底部操作 |
|---|---|---|---|---|
| 1 Welcome | `welcome_port_two` 任意帧（或 one→two 交叉） | 大标题“欢迎使用/Welcome” y=500–560；副标题 y=640 | HarmonyOS/HUAWEI logo 居中 y=300–450（760×139 / 700×141）；可选 “HarmonyOS 7” 38fp | 主按钮 “继续/Continue” y=H-330 |
| 2 Select language | `ball_bg` 帧 | “选择语言/Select language” 64fp y=220；说明 34fp y=330 | 语言卡片×4（720×160）从 y=520 起、间距 190px；首项右侧蓝点；简体中文/日本語/Español | “下一步/Next” y=H-330 |
| 3 Region select | `ball_bg` | “选择地区/Region” 60fp | `icon_select_region`@96px + 地区列表/自动配置 | “继续/Continue” |
| 4 Quick setup / WLAN | `ball_bg` | “快速设置/Quick setup” 64fp；说明 34fp | `quick_setup_animate_pad` 950×950 插画居中（y≈500–1450）或 WLAN 卡片列表；连接时 `connecting_to_network` 120×120 转圈；“WLAN/跳过” | “连接/Connect/下一步” |
| 5 Before you start（隐私/基本服务） | `ball_bg` | “开始前/Before you start” 60fp；说明 34fp | 3 个勾选项（隐私声明/用户协议/基本服务）卡片 720×160，复选框 44px；条款可点开 legal HTML | “同意并继续/Agree and continue” |
| 6 Enhanced services | `ball_bg` | “增强服务与用户体验改进” | 勾选列表（来自 `enhance_service_statements.json`，按服务显示；“全部开启/Enable all”） | “继续” |
| 7 Font size（可选） | `ball_bg` | “字体大小”/说明 | 字体缩放滑条/±按钮（`ic_font_size_add/minus` 96px）、预览文字 10–46fp | “下一步” |
| 8 Setting up | `ball_bg` | “正在设置你的设备/Setting up your device” 60fp | `setting_up_system_animage` 48×48 转圈（放大显示）；提示“正在加载系统数据”；超时提示+重启按钮 | “重启设备”（仅超时） |
| 9 Enter home | `enter_home` 视频帧 | “欢迎进入桌面/Welcome to your desktop” | 可选小艺通知卡（`vassistant_notify_sc.png` 533×533） | 自动/“开始使用” |

### 2.5 已生成的自绘参考 mock（1600×2560，浅背景深字、可直接给渲染器抄坐标）

| 文件 | 页面 |
|---|---|
| `assets/mocks/oobe-mock-01-welcome-1600x2560.png` | 欢迎页 |
| `assets/mocks/oobe-mock-02-language-1600x2560.png` | 语言选择（含简体中文/日本語） |
| `assets/mocks/oobe-mock-03-quicksetup-1600x2560.png` | 快速设置/WLAN |
| `assets/mocks/oobe-mock-04-privacy-1600x2560.png` | 隐私/基本服务 |
| `assets/mocks/oobe-mock-05-settingup-1600x2560.png` | 设置中 |

> mock 用 H7 HarmonyOS Sans / HarmonyOS Sans SC 字体，坐标即 1600×2560 像素，可直接作为自绘 OOBE 的布局基线。

## 3. 文案（真实资源文本，节选）

### 3.1 中文（从 `resources.index` 多语言串中按简体特征筛选，完整见 `assets/strings/ui-strings-zh-hans.txt`）

```
选择语言 / 下一步 / 返回 / 继续 / 同意并继续
仅门店场景支持自动创建 / 创建过程中请勿操作设备
正在加载 / 正在加载系统数据
此操作将退出当前设置 / 确认退出 / 取消
请展开手机继续 / 请展开电脑继续
有任何问题或建议 / 欢迎进入桌面负一屏 / 有问题找小艺
增强服务与用户体验改进 / 基本服务 / 声明 / 条款
放大字体 / 缩小字体 / 字体大小 / 设置字体大小
你知道如何调节字体大小吗 / 拖动控制条就可以调节字体大小哦
重启设备 / 系统加载超时 / 请点击下方按钮重启设备
```

### 3.2 英文（从 `resources.index` 值池 + 资源键对应，完整见 `assets/strings/ui-strings-en-curated.txt`）

```
Welcome / Select language / Next / Back / Continue / Skip
Quick setup / Connect to a network / Connect to Wi-Fi / WLAN
Before you start / HarmonyOS Privacy Statement / User Agreement
Basic services / Enhanced services / Agree and continue
Setting up your device / This may take a few minutes
Restart device / Something went wrong. Please restart your device.
Unfold your phone to continue / Cancel / Loading / Exit
Are you sure you want to exit? / Loading system data
System loading timed out / Tap the button below to restart your device
Font size / Enlarge font size / Reduce font size
Do you know how to adjust the font size?
Drag the slider to adjust the font size
Welcome to your desktop / Ask Xiao Yi for Help
Only available in retail stores. Please don't use the device during this process.
```

### 3.3 预渲染文字 PNG（无需在 preinit 里做 TTF 渲染）

`assets/text/en/`、`assets/text/zh/`：`text-{en,zh}-<slug>@{1x,2x}.png`（白字透明底，1x≈24px、2x≈48px），
涵盖 Welcome/Select language/Next/Back/Continue/Skip/Quick setup/Connect to Wi-Fi/Agree and continue/
Basic services/Enhanced services/Setting up your device/Welcome to your desktop/Restart device/隐私声明 等。
（用 H7 donor 的 `HarmonyOS_Sans.ttf` + `HarmonyOS_Sans_SC.ttf` 渲染；见 `assets/text/README.md`。）

## 4. 对 DBY 自绘 OOBE 的落地建议（首版 5 屏，与 30 次预算匹配）

1. **首版做 5 屏**：Welcome → Language → Quick setup/WLAN（静态列表即可）→ Privacy/Basic services → Enter home（可直接复用 H7 splash 的 last frame + 本目录 `oobe-enter-home-b.png`）。
2. 背景用 **`assets/images/canvas/oobe-ball-bg.png`**（1600×2560 已缩放好）或 welcome 视频帧（`oobe-welcome-bg-two-b.png`）；每屏可做 2–3 帧淡入。
3. 文字优先用 `assets/text/{en,zh}/*@2x.png` 贴图（无需字体引擎）；若渲染器已支持 TTF，用 `assets/fonts/HarmonyOS_Sans.ttf`。
4. 布局直接照 `assets/mocks/oobe-mock-0*.png` 的像素坐标；按钮/卡片素材 `assets/images/canvas/oobe-btn-primary-800x112.png`、`oobe-card-language-720x160.png`。
5. 交互（按键/触摸）暂时只需要“下一步/继续”推进；`page_configs.json` 的条件页先不做。
6. 真实 OOBE 的 **视频/动画**可作为 v2 增强：视频帧已抽出（`assets/frames/`），Lottie 内嵌图已抽出（`assets/images/lottie/`）。

## 5. 相关文件

- `assets/`：素材总目录（`MANIFEST.md` 含每个文件 sha256/尺寸）
- `assets/configs/`：page/media/privacy/enhance/basic 等真实配置 JSON
- `assets/legal/`：en/zh-Hans 隐私声明与版权 HTML（完整协议文本）
- `assets/specs/`：`palette.txt`、`sizes.txt`、`resource-values.json`、`lottie-specs.json`
- `assets/strings/`：`ui-strings-zh-hans.txt`、`ui-strings-en-curated.txt`、`key-value-map.tsv`
- `extract/HwStartupGuide/full/`：HAP 完整解包（只读副本，供再提取）
- `tools/`：解包/字符串/字体/帧/mock/manifest 的可复跑脚本（`SOURCES.md` 有清单）
