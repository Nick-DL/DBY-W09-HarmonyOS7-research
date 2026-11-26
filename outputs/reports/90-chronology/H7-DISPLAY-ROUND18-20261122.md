> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 鏄剧ず閾捐矾绗崄鍏疆锛氱敓浜ц€呰矾寰勭‘瀹炲瓨鍦紝RequestBuffer 浼氶樆濉?
鐢熸垚鏃堕棿锛?026-11-22 05:30锛堝寳浜椂闂达級
椤圭洰鏍癸細`D:\MatePad11\HarmonyOS7-DBY-W09`
涓婁竴杞細[H7-DISPLAY-ROUND17-20261122.md](H7-DISPLAY-ROUND17-20261122.md)
鏈疆缁撹锛歚Surface::CreateSurfaceAsProducer` 纭疄琚皟鐢紱鑺傜偣 Surface 鐨勫璞℃槸 **ProducerSurface**
锛坴ptr = `_ZTVN4OHOS15ProducerSurfaceE` + 0x10锛夛紱鐩存帴璋冪敤 `ProducerSurface::RequestBuffer` 浼?*闃诲**
锛堣€屼笉鏄珛鍒绘姤閿欙級銆傞潰鏉夸粛鏃犵敾闈€?
---

## 1. 姝诲惊鐜梺璇侊細鐢熶骇鑰呭垱寤虹‘瀹炴墽琛?
鎶?`Surface::CreateSurfaceAsProducer`锛坙ibsurface VA `0x7a57c`锛夊叆鍙ｆ敼鎴?`b .`锛?瀹㈡埛绔湪 `STEP display_sent` 涔嬪悗鍗℃锛坄CONNECT_PROBE_EXIT=124`锛夆啋 **璇ュ嚱鏁扮‘瀹炶璋冪敤**銆?锛堝疄楠屽悗 libsurface 宸茶繕鍘燂紝SHA `012d4cfd鈥 涓?staging 涓€鑷淬€傦級

## 2. 鑺傜偣 Surface 鐨勮韩浠?
杩愯鏃舵墦鍗帮細`node_surface vptr = libsurface VA 0x98218`锛岃€?`_ZTVN4OHOS15ProducerSurfaceE = libsurface VA 0x9a208`锛涗袱鑰呯浉宸?0x1ff0锛?浣?0x9a208 瀵瑰簲鏂囦欢鍋忕Щ 0x98208锛宍+0x10` 姝ｆ槸 0x98218 鈥斺€?鍗?**vptr 鎸囧悜 ProducerSurface 铏氳〃 +0x10**锛?杩欐槸澶氱户鎵?铏氬熀绫讳笅鏋勯€犲櫒鍐欏叆鐨勫亸绉诲舰寮忥紝璇存槑瀵硅薄纭疄鏄?**ProducerSurface**銆?
## 3. 鐩存帴 RequestBuffer 浼氶樆濉?
鐢ㄥ鍑虹殑
`ProducerSurface::RequestBuffer(sptr<SurfaceBuffer>&, sptr<SyncFence>&, BufferRequestConfig&)`
锛坄request_config`锛歸idth=1600, height=2560, format=3, usage=0锛夎皟鐢細

```text
STEP node_surface=7a3af13200 ctrl=0 vtable=7a3395a218
锛堥殢鍚庡崱浣忥紝娌℃湁鎵撳嵃 STEP request_buffer锛?CONNECT_PROBE_EXIT=124
```

鍗宠皟鐢?*杩涘叆浜嗙湡瀹炵殑缂撳啿鍖虹敵璇锋祦绋嬪苟闃诲**锛圧S 渚х敓浜ц€呮病鏈夊彲绔嬪嵆杩斿洖鐨?buffer锛夛紝
杩欎笌鈥滄湇鍔＄寤轰簡 layer/鐢熶骇鑰咃紝浣嗘病鏈夊彲鐢ㄧ殑 buffer 渚涚粰鈥濈浉绗︼紱
涔熷彲鑳戒笌鎴戜滑鎵嬪伐鏋勯€犵殑 `BufferRequestConfig` 瀛楁椤哄簭/usage 涓嶆纭湁鍏筹紙涓嬩竴杞厛鏍稿疄缁撴瀯甯冨眬锛夈€?
## 4. 涓嬩竴杞?
1. 鏍稿疄 `BufferRequestConfig` 鐨勭湡瀹炲竷灞€涓庡繀濉」锛堝挨鍏?`usage`/`timeout`锛夛紝閬垮厤鍥犱负鍙傛暟闈炴硶鑰岄樆濉烇紱
2. 鐢ㄩ潪闃诲鏂瑰紡锛堟垨甯?timeout 鐨勯厤缃級閲嶈瘯 RequestBuffer锛岀‘璁よ繑鍥炵爜锛?3. 鑻ョ‘瀹炩€滄棤鍙敤 buffer鈥濓紝璇存槑 RS 灞傜殑 buffer 闃熷垪娌℃湁琚?composer 娑堣垂锛岄渶瑕佸洖鍒?   composer HDI/VDI 涓€渚ф鏌?layer 鏄惁鐪熺殑鍔犲埌鏄剧ず閾捐矾锛?4. 鎷垮埌 buffer 鍚?mmap锛坉umb buffer 璺緞宸查獙璇佸彲鐢級濉壊 鈫?FlushBuffer 鈫?瑙傚療 composer trace銆?
## 5. 鐘舵€?
- 璁惧锛氶浂鍒峰啓闆堕噸鍚紱瀹夸富 samgr(942)/composer(1194) 瀛樻椿銆?- 瀹為獙瀹わ細`h7-rs-connect-linked-probe` 鏄綋鍓嶆帰閽堬紙浼氶樆濉炲湪 RequestBuffer锛夛紝
  `/lib64/libsurface.z.so` 宸茶繕鍘燂紝`h7-local-render-service.so` 宸茶繕鍘熶负鍘熷搴撱€?- 闈㈡澘鏃?H7 鐢婚潰锛岃Е鎽告湭寮€濮嬨€
---

## 6. 补充：加超时仍阻塞

把 `BufferRequestConfig` 的 timeout 字段（偏移 24）设为 3000ms 后重试，
`ProducerSurface::RequestBuffer` **仍然阻塞**（`CONNECT_PROBE_EXIT=124`，探针停在 `STEP node_surface` 之后）。
两种可能：

1. 我们对 `BufferRequestConfig` 的字段布局判断不准（timeout 不在偏移 24），实际仍是 0（无限等待）；
2. 生产者/消费者之间存在真正的死锁或没有消费者在收 buffer（composer 侧没有把该 layer 纳入消费）。

下一轮先离线核实 `BufferRequestConfig` 的真实布局（可以从 `libsurface.z.so` 里
`ProducerSurface::RequestBufferLocked` 的取值偏移反推），再决定是调参还是回到 composer 侧。