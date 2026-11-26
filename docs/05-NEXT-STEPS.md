# 优先研究缺口与可选方向

## A. 先把身份服务从“可查询”推进到“正确授权”

已归档证据：SA3503、六角色查找与 Token type 成功，但四个声明权限正例均返回 -1，负例也拒绝。先核对原版 JSON parser 实际读取的 `/etc/access_token/...`，与现 runner 绑定到 `/system/etc/access_token/...` 的视图是否一致。核对产品 variant 的定义扩展、特性集合、原生权限入库过程和库版本。**路径不一致是待证假设，尚无修复成功证据。**

对照原版 SDK 默认路径与显式 crossIpc 查询：仅默认失败时再定位内核 permission opcode/表 ABI；两者都失败时先核对定义装载与服务端权限记录，不应直接归结为内核。原厂 ioctl 1–4 与 H7 表操作差异是已有事实，但不能解释所有失败。

成功标准：同一服务轮次的身份映射、至少一项实际声明权限通过、未声明/不存在项仍拒绝，并记录后续 API 的真实返回。不要填造成功结果。

## B. 原版 foundation / appspawn / Settings

Settings 已核对 bundle `com.huawei.hmos.settings`、MainAbility、版本 `7.0.0.451`；module 名 `phone_settings` 同时声明 phone/tablet，不能凭名称判成手机专用。

准备了 BMS401、AMS180、AppMS501、DataObs182、CES3299 与窗口4606/4607的最小 profile，以及 appspawn/aa 和动态库闭包。没有成功启动这些完整应用服务或 Settings 的证据。先修复 A 的权限链，再以实际加载失败补齐资源/账号/签名/包扫描/沙箱/socket；原 init 配置中的 cgroup/mount 命令不能整套盲跑到宿主。

成功标准：真实系统 Ability 的生命周期、原版窗口/渲染节点、持续且变化的实际像素。必要时研究原生 UIContent 的直接承载，但不能换成模仿 Settings 的自绘页。

## C. 将真实页面缓冲接到面板

已有原生 GL readback 与 RS CLIENT_BUFFER 两条实证，二者目前不是同一次系统页输出。先验证所选页面的最终缓冲、格式/modifier、stride、同步与生命周期。再在原厂 recovery 环境沿既有 1600×2560@60 双 plane 路径提交；允许 CPU 复制，不能因离屏成功就推断物理提交正确。

DBY 的实时 Android VBlank 曾观测约120Hz，枚举候选为60Hz，不能混用。当前软件节拍是开发便利，最终显示/触控时序另验。

成功标准：同轮系统页像素、buffer/commit、真机面板画面可关联；超时/退出后正常恢复。

## D. 实体触摸闭环

重新按设备名与 ABS 能力识别手指 evdev，初始记录范围 X 0–12799/Y 0–20479；先确认方向、旋转与 H7 屏幕坐标。输入 SA3101 已有库加载/配置准备，完整注册和窗口派发未完成。最终必须实体手指触摸，不用 adb 点击替代验收。

## 更重的备选

| 方向 | 适用触发条件 | 代价/尚缺证据 |
| --- | --- | --- |
| Android SurfaceView 显示桥 | H7 页与像素稳定，但 recovery 提交继续被具体问题阻挡 | 缓冲传输、生命周期、输入回传；仍需真实 H7 页面 |
| 完整 HDF/新内核 | 明确缺失 ABI 无法在原厂内核条件下补齐 | 865 板级启动、原厂模块/触控/显示支持，不能以 compilecheck 代替 |
| 同源内核/QEMU 对照 | 区分供体服务配置错误与 DBY 内核行为 | 虚拟机结果只作对照，不算目标设备上屏 |
| 原生 ArkUI/UIContent 直接承载系统页 | 全部 AMS/BMS 链过重，且原版页存在可用入口 | 尚无该 Settings 页能独立运行的实证；禁止改成自绘 UI |

优先合并 A/B 的无重启实验，得到真实系统页后再合并 C/D 的少量受控启动，避免对重复诊断素材频繁刷写。
