> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 鏄剧ず閾捐矾绗簩杞細鍙娴嬫€т笌 BootAnimation 鍋滅偣瀹氫綅

鐢熸垚鏃堕棿锛?026-11-22 00:35锛堝寳浜椂闂达級
椤圭洰鏍癸細`D:\MatePad11\HarmonyOS7-DBY-W09`
涓婁竴杞細[H7-RS-TOKEN-AND-BOOTANIM-20261122.md](H7-RS-TOKEN-AND-BOOTANIM-20261122.md)
鏈疆缁撹锛氶摼璺熀绾垮彲澶嶇幇锛?*纭 BootAnimation 鍦?`bootevent.bootanimation.started` 涔嬪悗銆乣RequestFrame` 涔嬪墠缁撴潫锛孌BY composer 鍏ㄧ▼娌℃湁浠讳綍 buffer 鍔ㄤ綔**锛涘悓鏃舵煡鏄庘€滅湅涓嶅埌鍏蜂綋鎶ラ敊鈥濈殑鍘熷洜鏄?H7 鏃ュ織璧?**dict 鏍煎紡**锛屽苟鍑嗗濂戒簡涓夋潯鍙墽琛岀殑瀹氫綅鎵嬫銆傞潰鏉夸粛鏃犵敾闈€?
---

## 1. 鏈疆鍙鐜扮殑鍩虹嚎锛坄h7-anim-r2-final-20261122/`锛?
```text
SA10_READY=1
RENDER_ALIVE_AFTER_SA10=1
PARAM  SystemSetParameter name bootevent.bootanimation.ready    id:2 ret:0
PARAM  SystemSetParameter name bootevent.bootanimation.started  id:3 ret:0
PARAM  SystemSetParameter name bootevent.bootanimation.finished id:4 ret:0
BOOTANIMATION_EXIT=124          (timeout 20s 鏉€鎺夛紝杩涚▼娌″穿)
RENDER_ALIVE_AFTER_CLIENT=1
```

DBY composer trace 浠嶇劧鍙湁锛歚INIT(1600x2560@60) / REG_HOTPLUG / HOTPLUG_REGISTERED / HOTPLUG_REPLAY / MODES`锛?*娌℃湁** `CLIENT_BUFFER / LAYER_BUFFER / PREPARE / SET_MASTER / ADDFB / PRESENT`銆?
缁撹锛歚InitRsSocketNode`鈫抈AttachToDisplay` 鎴愬姛锛沗PlayPicture` 杩涘叆鍚庣珛鍗崇粨鏉燂紝鏈骇鐢熶竴娆?`RequestFrame`銆傝繖涓庝笂涓€杞垽鏂竴鑷达紝鏈疆琛ヤ笂浜嗏€滀负浠€涔堢湅涓嶅埌鍘熷洜鈥濄€?
---

## 2. 鍏抽敭鍙戠幇锛欻7 鏃ュ織鏄?dict 鏍煎紡锛屾枃鏈笉鍦ㄦ湰鏈?
HilogMsg 閲屽彧甯?**format id**锛岀湡姝ｇ殑瀛楃涓茬敱 hilogd 鐢?`/system/etc/hilog/*.json` 鐨?fmt 琛ㄨ繕鍘熴€傚疄楠屽娌℃湁 hilogd锛屾墍浠ワ細

- `OHOS::RS`銆乣RSRenderService`銆乣COMPOSER_SRV` 杩欑被璧?C++ `HiLog::Error(...)` 鎺ュ彛鐨勬棩蹇?*鏈夋鏂?*锛?- BootAnimation 鐨?`LOGI/LOGE`锛堝畯 鈫?`HiLogPrintDictNew`锛?*鍙湁 tag锛屾病鏈夋鏂?*銆?
鏃佽瘉锛歜ootanimation 閲岃繖浜涜皟鐢ㄧ偣鐨勫瘎瀛樺櫒甯冨眬锛坄0x16fe0`銆乣0x170a0`锛夐兘鏄?`HiLogPrintDictNew(w0=type, w1=level, w2=琛屽彿+鍩? x3=鏂囦欢鍚? x4=?, x5=fmt鍋忕Щ, x6=fmt 瀛楃涓?`锛?鍗虫牸寮忓寲瀛楃涓插湪 x6锛屽弬鏁板湪鍙樺弬閲屻€傝繖瑙ｉ噴浜嗕负浠€涔?verbose 绾у埆鍏ㄥ紑涔熻涓嶅埌閭ｅ彞 `rsSurface is nullptr`銆?
**涓嬩竴杞殑绗竴浠朵簨**锛氬啓涓€涓?`libhilog` 鏇胯韩锛屽鍑?`HiLogPrintDictNew` / `HiLogPrintComm`锛?鎶?x6 鎸囧悜鐨勬牸寮忓寲瀛楃涓插師鏍锋墦鍒?stderr銆傝繖鏍峰嵆浣挎病鏈?hilogd锛屼篃鑳界湅鍒扳€滃摢涓€鍙ユ棩蹇楄鎵撳嵃鈥濓紝
瓒充互瀹氫綅 `ExtractRSSurface` / `CreateVSyncReceiver` / `RequestFrame` 涓夐€変竴銆?
---

## 3. 鏈疆鍑嗗鐨勫畾浣嶆墜娈碉紙宸插氨缁紝鏈彇寰楃粨璁猴級

### 3.1 鏂偣鎺㈤拡

- 鐩爣鐐癸細`InitRsSurface` 涓?`bl ExtractRSSurface` 鐨勪笅涓€鏉℃寚浠わ紙VA `0x17018`锛夈€?- 琛ヤ竵锛歚work/patch_bootanimation_bp_extract.py` 鈫?`bootanimation-bp-extract`锛圫HA `7ad1e854鈥锛夈€?- runner 鏀寔锛歛nimation 鍒嗘敮鍙甫 `H7_MULTITHREAD=1 H7_BP_ORIGINAL=91030273`锛堟湰杞凡璇曪紝闅忓悗鍥炴粴锛夈€?- 缁撴灉锛?*鏂偣鏈懡涓?*锛屼笖璇ヨ疆 BootAnimation 杩?`ready` 閮芥病鍒?鈥斺€?澶氱嚎绋?ptrace 瀵?BootAnimation 鐨?  浜嬩欢绾跨▼/鏃跺簭鎵板姩澶ぇ锛岃繖鏉¤矾绾胯鎹㈡垚鈥滃崟绾跨▼ + 鍙?attach 涓荤嚎绋嬧€濇垨鐩存帴淇棩蹇椼€?
### 3.2 鑷爺 H7 瀹㈡埛绔殑 ABI 宸叉彁鍙?
浠?bootanimation `0x181e4..0x181fc` 鎷垮埌 `RSSurfaceNode::Create` 鐨勭簿纭皟鐢ㄧ害瀹氾細

| 瀵勫瓨鍣?| 鍚箟 |
|---|---|
| `x0` | `RSSurfaceNodeConfig*`锛堢粨鏋勪綋锛歴td::string SurfaceNodeName 鍦?+0x00锛宨sSync 鍦?+0x30锛?|
| `w1` | `RSSurfaceNodeType` = 3锛圫ELF_DRAWING_WINDOW_NODE锛?|
| `w2` | bool = 1 |
| `w3` | bool = 0 |
| `x4` | `std::shared_ptr<RSUIContext>`锛?6 瀛楄妭锛氬璞℃寚閽?+ 鎺у埗鍧楋級 |
| `x8` | sret锛氳繑鍥炵殑 `std::shared_ptr<RSSurfaceNode>` 鍐欏洖鍦板潃 |

鐩稿叧绗﹀彿宸茬‘璁ゅ瓨鍦ㄤ簬 `librender_service_client.z.so`锛?`RSSurfaceNode::Create / GetSurface / AttachToDisplay`銆乣RSUIDirector::Create`銆乣RSUIDirector::GetRSUIContext`銆?`RSSurfaceExtractor::ExtractRSSurface`锛涜€?`RSSurface::RequestFrame/FlushFrame` 鍦?`librender_service.z.so`锛?96 涓?RSSurface 绗﹀彿锛夐噷锛岄摼鎺ユ椂瑕佷竴骞跺甫涓娿€?
### 3.3 鐜鍋ュ．鎬?
- `unshare` 鍦ㄤ笂涓€杞?PID namespace 鍒氶攢姣佹椂浼氶棿姝囨€ц繑鍥?`EPERM`銆傚凡鍦?`capture_live_samgr_get.sh` 鍔狅細
  棰勬閲嶈瘯锛堟渶澶?12 娆?脳 4s锛? 杩愯澶辫触閲嶈瘯锛? 娆★級銆?- 涔嬪墠 hilog sink 杩愯 200s 涓嶉€€鍑猴紝浼氭妸 PID namespace 鍚婁綇锛屽鑷翠笅涓€杞?`unshare` 澶辫触锛?  鐜板湪鏀逛负 runner 缁撴潫鍚庣珛鍗?`kill $sink`锛宯amespace 鑳芥甯稿洖鏀躲€?- hilog sink 鏀硅繘锛氬崟鏉℃秷鎭竴娆?`write`銆乣SO_RCVBUF=8MB`銆乣tag\t姝ｆ枃` 鍗曡杈撳嚭锛屼涪琛屾槑鏄惧噺灏戙€?
---

## 4. 褰撳墠瀹為獙瀹ょ姸鎬?
| 椤?| 鍊?|
|---|---|
| SAMgr | `/data/local/tmp/h7-samgr-permission-nop`锛堟潈闄愰棬 NOP锛夛紝澶囦唤 `h7-permission-samgr-diag` |
| RS base 搴?| `librender_service_base-allow.z.so` 瑕嗙洊锛屽師浠?`h7-rs-base-orig.so` |
| hilog | 鍘熺増锛坴erbose 鐗堝浠藉湪 `h7-libilog-inner-verbose.so`锛?|
| BootAnimation | `bootanimation-picture-labpath`锛堝己鍒跺浘鐗囪矾寰?+ `/bootpic.zip`锛夛紝SHA `8a199d71鈥 |
| 绱犳潗 | `$ROOT/bootpic.zip`锛? 甯?PNG锛孲HA `36851ff5鈥锛?|
| 璁惧 | 闆跺埛鍐欓浂閲嶅惎锛涘涓?samgr(942)/composer(1194) 瀛樻椿锛涙棤閬楃暀瀹為獙杩涚▼ |

---

## 5. 涓嬩竴杞鍒?
1. **libhilog dict 鏇胯韩**锛堟渶楂樹紭鍏堬級锛氬鍑?`HiLogPrintDictNew`/`HiLogPrintComm`锛屾妸鏍煎紡鍖栧瓧绗︿覆鎵撳埌 stderr锛?   鐩存帴璇诲嚭 BootAnimation 鍋滃湪 `ExtractRSSurface` 杩樻槸 `RequestFrame`銆?2. 鑻ュ仠鍦?`ExtractRSSurface`锛氭鏌?client鈫扲S 鐨?surface producer 鍒涘缓锛坄RSClientToRenderConnection`锛夛紝
   澶ф鐜囪琛?HDF/`dev_mgr` 鎴栨敼鐢?lab 鐨?buffer VDI 妗┿€?3. 鑻ュ仠鍦?`RequestFrame`锛氭鏌?buffer 鐢宠閾撅紙`h7-dby-buffer-vdi.so`銆乣libdisplay_buffer_proxy`锛夛紝
   骞跺湪 DBY composer 渚у姞鎵撳嵃锛岀洰鏍囨槸鐪嬪埌 `ADDFB/PRESENT`銆?4. 棣栧抚涓婂睆鍚庣珛鍒绘媿鐓х暀璇侊紝鍐嶅仛瑙︽懜闂幆锛坄/dev/event2`锛夈€?
---

## 6. 璇佹嵁涓庡搱甯?
| 瀵硅薄 | SHA-256 |
|---|---|
| `hilog_sink`锛堟湰杞敼杩涚増锛?| `328bf16f344e1c17f5a536990b39ec402e7ffe48c4165d412e54bce2493e4dd5` |
| `bootanimation-picture-labpath` | `8a199d7172c16fc8aba331eaec04ef78243d2f87696e694d5263719b4374c2fd` |
| `bootanimation-bp-extract` | `7ad1e854a1196634ea72354428115f6df6aaf58d5086bca37091bea8b6a14036` |
| `bootpic-lab.zip` | `36851ff57afab109c971aac48c8bb0df4c56d8af891479a9218b2de58fcf362f` |

璇佹嵁鐩綍锛歚h7-anim-r2-final-20261122/`锛堝熀绾垮鐜帮級銆乣h7-anim-bp-20261122/`锛堟柇鐐瑰皾璇曪紝鏈懡涓級銆?`h7-anim-r2-verbose-20261122/`锛坴erbose 鏃ュ織鏍锋湰锛夈€
---

## 7. 补充：dict 日志替身（本轮末尾）

已实现 `work/libhilog_dicttrace.c` + `work/build_hilog_dicttrace.sh`（产物 SHA `a669db7e…`），
导出 `HiLogPrintDictNew` / `HiLogPrintComm`，按观察到的调用约定把 x3（文件名）、x6（格式化字符串）
打到 stderr。部署在 `$ROOT/lib64/libhilog_dicttrace.so`，由 runner 的 animation 分支用
`LD_PRELOAD=/lib64/libhilog_dicttrace.so` 注入。

两次实测（原版 hilog / verbose hilog 各一次）：

```text
run.out 行数：834 / 6756
H7DICT 命中：0 / 0
```

即 **LD_PRELOAD 注入没有生效**（或符号解析未走到替身），需要下一轮改为：
把 `$ROOT/lib64/libhilog.so` 整个替换成替身（导出完整符号表，dict 两条打印、其余置空），
或先做一次“最小 LD_PRELOAD 生效性验证”（带 `.init_array` 的探针 .so 打印一行）。

期间还确认：`unshare` 的 EPERM 窗口比预想长（>60s），capture 脚本已把预检提到 40×8s，
并在两次运行之间留 ~100s 冷却后可以稳定成功。

## 8. 本轮实际完成度

- 能稳定复现：SA10 → connect token → BootAnimation 创建节点并 attach → 进入 picture 路径后立即结束。
- 未能定位具体失败点：缺可读日志、断点扰动大、注入未生效。
- 面板仍无 H7 画面；触摸未开始。