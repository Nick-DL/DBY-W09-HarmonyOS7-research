> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 原生 GL 帧与真实像素读回

日期：2026-11-22。项目 `D:\MatePad11\HarmonyOS7-DBY-W09`；材料 `work/rs-frame-audit-20261122`。
前序：[原版参数监听服务与 RS 存活](H7-PARAM-WATCHER-RS-LIVENESS-20261122.md)。

## 本轮结论与目标边界

**已从 DBY 实机上的真实 H7 BootAnimation / Drawing / RSSurfaceOhosGl 路径取得三张不同的1600×2560 RGBA原始帧。** 每张16384000字节，CoreCanvas::ReadPixels返回true；逐字节比对均符合播放器对诊断源图片的5倍缩放、居中和黑色背景处理。PNG只是原RGBA无损编码，未修改像素，也没有用主机生成的预期图片替换捕获结果。

这证明H7原生组件可以在当前隔离环境解码、绘制并提供真实像素。**这是诊断素材的渲染验证，不是H7设置/桌面，不是物理面板照片，也未验证触摸交互。** RS compositor仍无CLIENT_BUFFER/PREPARE/COMMIT，正常Android会话没有接管面板。完整目标继续有效。

第一阶段“仅创建EGLContext、手工NativeWindow提交”的证据已向前推进到原生组件真正绘制；允许CPU复制的显示路线现在有了具体像素来源。对Settings/ArkUI的通用捕获点仍需核实，不能将本轮BootAnimation固定指令位置直接当成所有应用的捕获接口。

## 直接堵点与精确修正

原生图片路径此前读出4个ZIP条目，却没有进入Drawing解码。新客户端日志按已核对ABI解出原HiLogPrintDictNew的格式和值，观察到第一张图片 `memcpy_s failed`。

实际调用：

```text
copy1: max=856 count=856 rc=0
copy2: max=0 count=0 rc=34
caller: bootanimation ReadImageFile +0x275f4
provider: /lib64/lib2d_graphics.z.so
```

WKI原始ReadImageFile在0x275c4读ZIP，0x275f0先调用memcpy_s，随后0x27600才检查读取字节数是否为0。这使已到EOF的零字节复制失败，并把刚读好的图片丢弃。不是图片解码器返回失败，也不能据此断言旧内核缺少渲染接口。

兼容处理仅在已确认的调用返回位置0x275f4、max=count=0、源/目标均非空时跳过没有数据的复制。所有非零数据复制、其他位置及参数异常仍转发原实现。没有把任何越界复制改成成功，没有替换解码结果，没有生成替代frame/canvas。

作用范围是客户端预加载库。BootAnimation部署副本SHA256仍为8a199d7172c16fc8aba331eaec04ef78243d2f87696e694d5263719b4374c2fd，对应既有picture-labpath版本：此前已有跳过RS等待、图片分支和ZIP路径修改；本轮未增加对其绘制代码的二进制修改。

## 真实绘制与像素证据

修正后四张图片Drawing::Image::MakeFromEncoded均返回1，读取字节分别856/857/856/856。播放器报告 `pic num:4`。

原版StartTrace标记证实三次RequestFrame、drawRect、drawImageRect、FlushFrame。只看RSSurface成员符号拦截是否命中会漏掉原生虚调用，不能据此认定没有绘制。

通过原始Draw的已核对寄存器/栈位置，观察到：

- surface实际类型：RSSurfaceOhosGl。
- RequestFrame返回类型：RSSurfaceFrameOhosGl，三个不同的真实对象。
- 三轮绘制请求：1600×2560，图片索引1、2、3，总数4。原播放器先递增索引，因此本轮未绘制pic00。

在原生OnDraw结束、Flush前的StartTrace调用点0x20e78，取得真实frame；按原生Draw已使用的vtable+0x30调用GetCanvas，再调用供体CoreCanvas::ReadPixels(ImageInfo, pixels, rowBytes, 0, 0)。ImageInfo的布局和RGBA8888/PREMUL枚举以供体代码与官方头文件交叉核对。输入缓冲区先清零；只有ReadPixels成功才保存。

| 帧 | 原始文件 | SHA256 | 非黑像素 |
| --- | --- | --- | ---: |
| 1 | native-frame-1.rgba | 1ad6f0c19ae7dd3ec419338ea82d18e6402a421ac5f2f1a005ccaff534a0fc60 | 2560000 |
| 2 | native-frame-2.rgba | 5538325da8b6d06f94ab55f1163e5885532c7db3844ecc196f0639ecea838da9 | 2560000 |
| 3 | native-frame-3.rgba | 2ed6a96816326ae0195e7802c8f1a7db14385b718b7bc0b8c354c7bd86b6e6b1 | 2560000 |

每张只有预期的黑色、白色及对应源图底色，alpha为255。显示区域为1600×1600，顶端y=480；剩余上下区域为黑。与源ZIP中pic01/02/03的缩放/位置逐字节一致，三个hash不同。设备端sha256也与拉回文件一致。见native-pixel-evidence.json及同名PNG。

该读回会同步绘制并增加开销。本轮证明三帧内容及获取路径，不证明60fps持续输出或完整GPU驱动适配。客户端20秒、RS35秒为本轮预设观察上限；不是长期稳定性验收。前轮65秒/13次watchdog检查的结果仍保留。

## 复现与材料

已验证设备入口：

```powershell
& 'D:\Program Files\platform-tools\adb.exe' -s DEVICE_SERIAL_REDACTED shell "su --no-pty -c 'unshare -m -f /data/local/tmp/h7-private-mount-exec /system/bin/sh /data/local/tmp/h7-rs-frame-audit-20261122/run_frame_pixels_foreground.sh > /data/local/tmp/h7-rs-frame-audit-20261122/frame-pixels-run.out 2>&1'"
```

- 代码：frame_pixels_trace.cpp、trace_origin.S、frame_pixels_launcher.cpp。
- 构建：build_frame_pixels_trace.sh，经沙箱外WSL Ubuntu Clang21执行。
- 隔离入口：run_frame_pixels_device.sh / run_frame_pixels_foreground.sh。沿用真实参数SA3901、SAMgr、RS、Mesa、buffer mapper/import、timed软件VBlank和禁止面板提交配置。仅挂载命名空间隔离，PID/network共享，Binder使用既有独立端点。
- 输出：frame-pixels-client.log、frame-pixels-rs.log、frame-pixels-run.out、frame-pixels-hilog.log、frame-pixels-composer.log。
- 原始失败与逐步验证：frame-copy、frame-eof、frame-draw、frame-origin前缀日志；汇总frame-progress-summary.json。
- 原始像素与无损预览：native-frame-{1,2,3}.rgba / .png。
- 结束核验：postflight-pixels-20261122.json。

不要并发运行共享实验根/Binder的脚本。每轮拉回日志后再开始下一轮。

早期frame-origin日志中的 `flushed_frame` 标签读取错了对象：Draw在0x20e80把x19从BootPicturePlayer改成surface，继续按player字段+0x90读取会得到RSSurfaceNode。它不证明frame类型异常。最终frame_pixels版本已改为flush_surface；真实requested_frame来自原始RequestFrame返回slot，证据不依赖这个错误标签。

## 系统页与窗口服务的新线索

继续检查了原版 libsms.z.so（文件名实际为libsms.z.so，无空格），从system.img提取到window-service/system/lib64/platformsdk，429792字节。

它包含生产组件MockSessionManagerService：构造函数0x489fc在0x48a48传入SystemAbility id=0x11fe，即4606；原始RegisterMockSessionManagerService位于0x59614，并在0x5970c调用MakeAndRegisterAbility、0x597bc调用Publish。不能因为类名含Mock就把它当自写测试桩；它是供体原始组件。

当前尚未在实机调用该注册路径，也未验证WMS/SceneBoard会话功能。仅将foundation profile的libwms换名，并不能证明完整窗口服务就绪。下一步应核对生产调用顺序和实际服务对象，尝试按原始接口注册4606，并与原版ScreenSessionManager 4607合并验证。libscreen_session_manager依赖libsms并调用其原始接口，是值得优先检查的路径。原版Settings HAP、BMS/AMS/appspawn准备仍沿用system-page-bootstrap-20261122。

## 后续顺序

1. 以真实Settings本地页/原生向导或桌面为目标，补齐window/foundation/ability/appspawn和输入依赖。利用新发现的原版SA4606实现核实“找不到libwms文件”的实际含义，避免仅凭旧profile文件名停下。
2. 保留RS真实消费/输出的研究，但不必把最终CLIENT_BUFFER当成所有显示方案的前置条件。已验证CoreCanvas像素读回，允许的CPU复制路线可以将真正H7渲染结果接到DBY recovery双plane KMS；具体系统页捕获点、帧同步及连续刷新仍需实测。
3. 在真实系统页面可运行后合并recovery面板输出与H7触屏派发，保存同轮真实面板画面、渲染和实体手指改变页面的证据。当前三张诊断图片不能替代该验收。

本轮零重启/零分区刷写/零面板接管。Binder 1e4:6恢复root:root0600；boot_id与前轮相同，宿主samgr942、QTI composer1194正常，无剩余本轮render_service/param_watcher。目标保持进行中。

官方源码核对：[BootPicturePlayer](https://github.com/openharmony/graphic_graphic_2d/blob/master/frameworks/bootanimation/src/boot_picture_player.cpp)、[ImageInfo](https://github.com/openharmony/graphic_graphic_2d/blob/master/rosen/modules/2d_graphics/include/image/image_info.h)、[颜色枚举](https://github.com/openharmony/graphic_graphic_2d/blob/master/rosen/modules/2d_graphics/include/draw/color.h)。上游源码用于核对，实际控制流与ABI以本轮供体反汇编和实机结果为准。
