> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 鏄剧ず閾捐矾绗洓杞細preload 閫氶亾鐨勮竟鐣屼笌鍩虹嚎绋冲畾

鐢熸垚鏃堕棿锛?026-11-22 01:35锛堝寳浜椂闂达級
椤圭洰鏍癸細`D:\MatePad11\HarmonyOS7-DBY-W09`
涓婁竴杞細[H7-DISPLAY-ROUND3-20261122.md](H7-DISPLAY-ROUND3-20261122.md)
鏈疆缁撹锛?*纭 LD_PRELOAD 鍦ㄥ疄楠屽 chroot 閲屼笉鍙敤浜?BootAnimation**锛堣繛涓€涓┖ preload 閮戒細璁?`librender_service_client.z.so` 鍔犺浇澶辫触銆佽繘绋嬩互 127 閫€鍑猴級锛涙暣搴撴浛鎹㈠彲琛屼絾浼氬穿銆傚熀绾垮凡鎭㈠骞跺鏍搞€?
---

## 1. 鏈疆瀹為獙涓庣粨璁?
| 璇曢獙 | 缁撴灉 |
|---|---|
| 闈欐€佸惎鍔ㄥ櫒 `h7_exec_preload`锛坈hroot 鍐呰鐜鍙橀噺锛?| **鍙敤**锛氱敤瀹冭窇 `/hilog_sink` 姝ｅ父杈撳嚭 |
| `LD_PRELOAD` + 鑷爺 dict 鏇胯韩锛? 绗﹀彿锛?| BootAnimation 閫€鍑?**127**锛宍librender_service_client.z.so` 鍔犺浇澶辫触 |
| `LD_PRELOAD` + **绌?* preload锛堜粎鏋勯€犲嚱鏁帮級 | 鍚屾牱 **127** 鈥斺€?璇存槑涓嶆槸绗﹀彿闂锛屾槸 preload 鏈哄埗鏈韩 |
| 鏁村簱鏇挎崲 `libhilog.so`锛坄libhilog_trace.so`锛?| 鍙姞杞姐€佽兘鎵撳嚭 dict 姝ｆ枃锛堜笂涓€杞?126 鏉★級锛屼絾闅忓悗 SIGSEGV |
| 鎭㈠鍘熷璋冪敤锛堝甫 `LD_LIBRARY_PATH`锛?| 鍩虹嚎鎭㈠锛歚SA10_READY=1`銆乣ready/started/finished`銆侀€€鍑?124 |

### 涓轰粈涔?preload 涓嶅彲鐢?
鍗充娇 preload 搴撳彧鍖呭惈涓€涓瀯閫犲嚱鏁帮紝`bootanimation` 渚濊禆鐨?`librender_service_client.z.so` 涔熷姞杞藉け璐ワ細

```text
Error loading shared library librender_service_client.z.so: (needed by /animation-probe/bootanimation-skip-rs-wait)
Error relocating ...: _ZN4OHOS5Rosen12RSUIDirector6CreateE...: symbol not found
```

鍥犳鍚庣画璇?BootAnimation 鏃ュ織鍙兘璧扳€滄暣搴撴浛鎹⑩€濊矾绾匡紝涓斿繀椤昏В鍐虫浛鎹㈠悗鐨勫穿婧冦€?
### 鏁村簱鏇挎崲鐨勫穿婧冪偣

鏇挎崲鍚庢棩蹇楀埌 `GetConnectToRenderMap ... set screen change callback end.` 涓烘锛?闅忓悗 `BOOTANIMATION_EXIT=139`锛宍pc` 钀藉湪 `/lib/ld-musl-aarch64.so.1`锛堝姩鎬侀摼鎺ュ櫒鍐呴儴锛夈€?涓嬩竴杞鎶婃浛韬敼鎴愨€?*鎵撳嵃鍚庤浆鍙戝埌 libhilog_inner**鈥濈殑褰㈠紡锛坄dlopen("libhilog_inner.so")` + 鐩存帴璋冪敤鍏跺鍑虹鍙凤級锛?鎶婂壇浣滅敤闄嶅埌鏈€灏忥紝鍐嶇湅杩欐槸涓嶆槸鏇胯韩瀵艰嚧鐨勫穿婧冦€?
---

## 2. 鍩虹嚎澶嶆牳锛坄h7-anim-r4-final-20261122/`锛?
```text
SA10_READY=1
PARAM  bootevent.bootanimation.ready   ret:0
PARAM  bootevent.bootanimation.started ret:0
PARAM  bootevent.bootanimation.finished ret:0
BOOTANIMATION_EXIT=124
composer: INIT / REG_HOTPLUG / HOTPLUG_REGISTERED / HOTPLUG_REPLAY / MODES
```

閾捐矾姝ｅ父锛屼粛鏃犱换浣?buffer 涓婂睆銆?
---

## 3. 涓鸿嚜鐮斿鎴风鍋氱殑绗﹀彿璋冩煡锛堜笅涓€杞敤锛?
- `bootanimation` 鐨?NEEDED 閲?*娌℃湁** `librender_service.z.so`锛屽彧鏈?`librender_service_client.z.so`锛?- 璇?client 搴撳鍑?`RSSurfaceNode::Create/GetSurface/AttachToDisplay`銆乣RSUIDirector::Create/GetRSUIContext`銆?  `RSSurfaceExtractor::ExtractRSSurface`锛屼絾**娌℃湁** `RSSurface::RequestFrame/FlushFrame` 鐨勭鍙凤紱
- 璇存槑 `RequestFrame/FlushFrame` 瑕佷箞鏄櫄鍑芥暟锛堣蛋 vtable锛夛紝瑕佷箞鏄ご鏂囦欢鍐呰仈銆佺敤鍏跺畠瀵煎嚭鍘熻瀹炵幇銆?  涓嬩竴杞厛鍦?bootanimation 鍙嶆眹缂栭噷纭 `rsSurface_->RequestFrame(...)` 鐨勫疄闄呰皟鐢ㄥ舰鎬侊紙vtable 妲戒綅鎴栧唴鑱斿師璇級锛?  鍐嶅喅瀹氳嚜鐮斿鎴风鎬庝箞鍐欍€?
---

## 4. 鐘舵€佷笌涓嬩竴姝?
- 璁惧锛氶浂鍒峰啓闆堕噸鍚紱瀹夸富 samgr(942)/composer(1194) 瀛樻椿锛涘疄楠屽 `libhilog.so` 涓哄師鐗堛€?- 瀹為獙瀹ゆ柊澧炴枃浠讹細`$ROOT/lib64/libnoop_preload.so`锛堢┖ preload 鎺㈤拡锛夈€乣$ROOT/lib64/libhilog_dicttrace.so`銆?  `$ROOT/h7_exec_preload`锛堝潎涓哄疄楠屼欢锛屼笉鍙備笌姝ｅ父璺緞锛夈€?- 涓嬩竴姝ヤ紭鍏堢骇锛?  1. 杞彂寮?libhilog 鏇胯韩 鈫?璇诲嚭 `callback end` 涔嬪悗鐨勭湡瀹炶蛋鍚戯紙鏄惁宕┿€佸穿鍦ㄥ摢涓€姝ワ級锛?  2. 鑻?bootanimation 浠嶇劧宕╋紝杞嚜鐮斿鎴风锛氭寜 bootanimation 鐨勮皟鐢ㄧ害瀹氬垱寤?`RSSurfaceNode` 骞?`AttachToDisplay`锛?     鍐嶆妸 `RequestFrame` 鐨勮皟鐢ㄥ舰鎬侊紙vtable/鍐呰仈锛夊涓婏紱
  3. 棣栧抚涓婂睆鍚庣珛鍗冲仛 composer `ADDFB/PRESENT` 璇佹嵁涓庣湡鏈烘媿鐓с€
---

## 5. 补充：`RSSurface::RequestFrame` 的调用形态（已确认）

从 `bootanimation` 的 `Draw()` 反汇编（`0x20dac..0x20eac`）可确定 RSSurface 是**虚接口**，调用约定如下：

```text
x20 = rsSurface_            (this->0x80)
x23 = [x20]                 (vtable)
x9  = [x23, #0x20]          -> RequestFrame
x8  = sp                    (sret：返回 sptr<RSSurfaceFrame>)
x0  = rsSurface_
w1  = windowWidth_          (this->0x44)
w2  = windowHeight_         (this->0x48)
x3  = 0, w4 = 1, w5 = 0
blr x9
```

- `RequestFrame` = **vtable +0x20**，返回帧指针写在 `sp`（空帧 → `cbz` 走 `draw frame is nullptr` 分支）；
- `FlushFrame` = **vtable +0x28**，调用参数 `(surface, frame, 0)`；
- 帧对象上 `GetCanvas` = **vtable +0x30**（供 Skia 画布路径使用）。

结论：自研客户端不需要 `RequestFrame` 的导出符号，只要从 `RSSurfaceExtractor::ExtractRSSurface`
拿到 RSSurface 的 sptr，按上面的槽位调用即可申请/提交帧。这为下一轮“最小首帧客户端”扫清了最后一个 ABI 疑问。