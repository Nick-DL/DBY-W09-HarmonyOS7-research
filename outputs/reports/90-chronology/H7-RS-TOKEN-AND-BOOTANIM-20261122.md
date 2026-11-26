> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 显示链路：SA10 打通后首次进入 BootAnimation 画面路径

生成时间：2026-11-22 00:10（北京时间）
项目根：`D:\MatePad11\HarmonyOS7-DBY-W09`
上一轮：[H7-TOKEN-MILESTONE-20261121.md](../10-milestones/H7-TOKEN-MILESTONE-20261121.md)
本轮结论：**客户端到 RenderService 的授权与连接完全打通（screenId=0 + 真实 connect token 可重复复现），并让真实 H7 系统组件 BootAnimation 走到“创建 display/surface 节点 + attach 到屏幕 0 + 进入 bootpic 图片序列路径”**。面板仍无画面：BootAnimation 在请求首帧之前停下，DBY composer 尚未收到任何 buffer。

---

## 1. 可复现的成功链路（本轮新增）

同一轮内（`h7-live-token-20261121/`、本轮复测一致）：

```text
客户端 rs_connect_to_render_linked_probe
  -> SAMgr code 12 (CheckSystemAbilityImme, SA 10)
  -> 权限门已 NOP：回复 28:8（含 SA10 代理对象）
  -> RenderService 接口码校验已放行：真实数据回复（8/12/20/24 字节）
  -> CONNECT screenId=0
  -> SCREEN_IDS 非空（begin/end/cap 指针有效）
  -> MODE0 1600x2560@60
  -> CONNECT screen=0 token=0x7209e76f80（非空）
```

两处私有实验室补丁（都不碰设备安装与宿主策略）：

| 补丁 | 位置 | 作用 |
|---|---|---|
| SAMgr 权限门 NOP | `/data/local/tmp/h7-samgr-permission-nop`（已复制为 `h7-permission-samgr`） | `0x8ed30` 的 `tbz` 改 NOP |
| RS 接口码校验放行 | `librender_service_base.z.so` `0x4e02f0` → `mov w0,#1; ret` | SA10 stub 不再拒绝实验身份 |

备份：`h7-permission-samgr-diag`、`h7-rs-base-orig.so`（SHA `0a699e23…`）。

---

## 2. BootAnimation（真实 H7 系统组件）推进到哪一步

### 2.1 已确认执行到的阶段

hilog 里可读到（`h7-anim-*` 证据目录）：

```text
BootAnimation 解析配置失败 -> create default config
BootAnimationStrategy: GetConnectToRenderMap / OnScreenChanged
RSSurfaceNode 创建：节点名 "BootAnimationNode"
SystemSetParameter bootevent.bootanimation.ready  = true   <-- AttachToDisplay(0) 之后
SystemSetParameter bootevent.bootanimation.started = true   <-- 进入 PlayPicture
SystemSetParameter bootevent.bootanimation.finished= true   <-- 很快结束
```

即：`RSUIDirector::Create(token)` → `RSDisplayNode::Create` → `RSSurfaceNode::Create(SELF_DRAWING_WINDOW_NODE)` → `AttachToDisplay(0)` 全部成功。

### 2.2 为进入图片路径做的两个实验补丁

默认 BootAnimation 走视频路径（`file://system/etc/graphic/bootvideo.mp4`），实验室没有媒体服务，必然卡在 AVCodecClient。因此：

| 补丁 | 偏移 | 作用 |
|---|---|---|
| `IsBootVideoEnabled` → `mov w0,#0; ret` | `0x15bc0` | 强制走 `PlayPicture` |
| 常量 `/system/etc/graphic/bootpic.zip` → `/bootpic.zip` | `0x8805` | 实验室 `/system/etc` 不可写，改读 chroot 根下我们放的 zip |

产物：`work/bootanimation-donor/bootanimation-picture-labpath`
（SHA `8a199d71…`，对应 manifest：`H7-BOOTANIMATION-PICTURE-PATCH.json`、`H7-BOOTANIMATION-PICHPATH-PATCH.json`）

配套素材：`work/make_bootpic_zip.py` 生成 `bootpic-lab.zip`（4 张 320×320 PNG，颜色 + 移动白条），部署到
`/data/local/tmp/h7-composer-wrapper-20261114/bootpic.zip`（SHA `36851ff5…`），chroot 内路径 `/bootpic.zip`。

### 2.3 停在哪里

`bootevent.bootanimation.started` 之后 ~140 行日志就出现 `finished`，且 **DBY composer trace 始终只有**：

```text
INIT a=640 b=a00 c=3c
REG_HOTPLUG / HOTPLUG_REGISTERED / HOTPLUG_REPLAY
MODES a=640 b=a00 c=3c
```

没有任何 `CLIENT_BUFFER / LAYER_BUFFER / PREPARE / SET_MASTER / ADDFB / PRESENT`，说明 `RSSurface::RequestFrame()` 之前就结束了。

最可能的两处（下一轮直接验证）：

1. `RSSurfaceExtractor::ExtractRSSurface(node)` 返回空（客户端到 RS 的 surface 生产者建立失败，历史遗留的 HDF/`dev_mgr` 依赖）；
2. `CreateVSyncReceiver` + `Init()` 失败，导致 `Play()` 直接 `Stop()`。

两者都会打 LOGE，但当前 hilog 抓包里 **存在 `write socket failed, dropped` 丢行**（本轮 7 次），失败行可能正好被丢。

---

## 3. 本轮新增工具（重要）

### 3.1 hilog 接包器（H7 组件不再“无声”）

`work/hilog_sink.c` + `work/build_hilog_sink.sh`：

- 在实验同一 netns 内 `chroot $ROOT /hilog_sink /dev/unix/socket 200`；
- 绑定实验室根的 `hilogInput/hilogOutput/hilogControl`（SOCK_DGRAM）；
- 把收到的 HilogMsg 直接打到 run.out（`/data/local/tmp/h7cap/run.out`）。

效果：能读到 `SAMGR / PARAM / OHOS::RS / RSRenderService / RSMainThread / RSClientToRenderConnection / Vsync / DISP_HDI_COMP / skia / BootAnimation` 等真实 H7 日志。

已知缺陷：HilogMsg 还没按结构体精确解析（tag 与正文被拆成多行），且高日志量时会丢行；下一轮按
`len/level/pid/tid/domain/time/tag/msg` 精确解码，并把 sink 输出改成批量写。

### 3.2 verbose 日志补丁（可选）

`work/patch_hilog_verbose.py`：把 `HiLogIsLoggableInner`（`0x16e0c`）改成 `mov w0,#1; ret`，LOGD 也放行。
**注意**：verbose 下日志量涨到 ~5 万条/轮，反而触发丢行，定位单点问题时才用；日常保持原版
（已恢复，备份 `/data/local/tmp/h7-libilog-inner-orig.so`）。

### 3.3 采集脚本

`work/capture_live_samgr_get.sh`：输出目录改为 `/data/local/tmp/h7cap`，启动 sink，支持动画进程抓取
（`ps` 里同时匹配 `rs_connect` 与 `bootanimation`）。

---

## 4. 环境问题记录

- `/data/local/tmp` 下**由 root 新建的 755 目录，root 自己无法在其中创建文件**（`touch` → EACCES，
  `chmod` → EPERM），但 777 目录或 shell 创建的目录正常。疑似 FBE/属性问题，未深究。
  规避：采集目录一律用 777（`/data/local/tmp/h7cap`），实验室根本身是 777，可写。
- 裸 `su` 下 `chroot` 返回 `EPERM`；chroot 必须在 `unshare -m` + `h7-private-mount-exec` 内执行（runner 内已如此）。
- 旧采集目录 `/data/local/tmp/h7-live-capture`、`h7-live-capture2` 已变成不可写，弃用。

---

## 5. 下一轮计划（按优先级）

1. **定位 PlayPicture 停点**：先用 verbose sink + 提高接收缓冲，确认
   `ExtractRSSurface` / `CreateVSyncReceiver` / `RequestFrame` 哪一步返回空；必要时对
   `RSSurfaceExtractor::ExtractRSSurface`、`RSInterfaces::CreateVSyncReceiver` 下断点。
2. **buffer 申请链路**：若卡在 `RequestFrame`，核查 H7 buffer VDI（`h7-dby-buffer-vdi.so`）与
   `libdisplay_buffer_proxy` 的实现是否被调用（composer trace 里加打印）。
3. **首帧上屏**：目标是在 DBY composer trace 看到 `ADDFB/PRESENT`，并同时保存真机画面。
4. **触摸闭环**：首帧之后接 `/dev/input/event2`（H7 侧直接读或 SA 3101），实体手指触发状态变化。

---

## 6. 证据与哈希

| 对象 | SHA-256 |
|---|---|
| `bootanimation-picture-labpath` | `8a199d7172c16fc8aba331eaec04ef78243d2f87696e694d5263719b4374c2fd` |
| `bootpic-lab.zip` | `36851ff57afab109c971aac48c8bb0df4c56d8af891479a9218b2de58fcf362f` |
| `librender_service_base-allow.z.so` | `00e62644dd624e70b627a5d1c5c9e55c36ebe41dbb7f058b9854a6da7c53e104` |
| `libhilog_inner-verbose.so` | `fbec4d9a870b6f792d426ce8a8f7cc072d8258e614f4f26e869ed309feb537f5` |
| `samgr-permission-nop` | `90dd9f059912085ba9f14ad3313dd4c6dd211a8f2f25ea9c1e38a5cc00dd3881` |

证据目录：

- `h7-live-token-20261121/`：screenId=0 + 非空 token 成功轮；
- `h7-anim-picture3-20261121/`：picture 路径最新轮（含 lifecycle 三连参数）；
- `h7-anim-verbose-20261121/`：verbose hilog 大样本；
- `outputs/reports/H7-RS-ACCESS-VERIFIER-PATCH.json` 等补丁清单。

---

*本轮零刷写、零重启；宿主 samgr(942)/composer(1194) 存活；未创建/卸载 binderfs；未改宿主 SELinux。*