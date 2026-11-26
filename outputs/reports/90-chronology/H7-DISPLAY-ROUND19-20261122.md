> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 鏄剧ず閾捐矾绗崄涔濊疆锛歊equestBuffer 鍗″湪鍚戞湇鍔＄娑堣垂鑰呯殑鍚屾璇锋眰

鐢熸垚鏃堕棿锛?026-11-22 05:40锛堝寳浜椂闂达級
椤圭洰鏍癸細`D:\MatePad11\HarmonyOS7-DBY-W09`
涓婁竴杞細[H7-DISPLAY-ROUND18-20261122.md](H7-DISPLAY-ROUND18-20261122.md)
鏈疆缁撹锛歚BufferRequestConfig` 鐨勫竷灞€宸叉寜涓婃父婧愮爜鏍稿疄锛堟垜浠殑濉硶姝ｇ‘锛夛紱`RequestBuffer` 鐨勯樆濉?**涓嶆槸鍙傛暟闂**锛岃€屾槸瀹冨悜鏈嶅姟绔紙handle 6 鐨勪唬鐞嗭級鍙戝嚭鍚屾璇锋眰鍚?*涓€鐩存嬁涓嶅埌鍥炲**銆?
---

## 1. 缁撴瀯甯冨眬鏍稿疄

涓婃父 `surface_type.h` / `buffer_queue.h` 鐨勫畾涔夐『搴忥細

```text
int32_t  width;
int32_t  height;
int32_t  strideAlignment;
int32_t  format;
uint64_t usage;
int32_t  timeout;
... colorGamut / transformType 绛?```

涓庢垜浠帰閽堥噷鐨勫～娉曚竴鑷达紙width@0銆乭eight@4銆乻trideAlignment@8銆乫ormat@12銆乽sage@16銆乼imeout@24锛夈€?鎵€浠ヤ笂涓€杞€滃彲鑳藉竷灞€涓嶅鈥濈殑鐚滄祴鍙互鎺掗櫎銆?
## 2. 闃诲鐐癸細鍚屾 binder 璇锋眰娌℃湁鍥炲

鎺㈤拡鍦?`ProducerSurface::RequestBuffer` 鍐呯殑鏈€鍚庝竴娆″姩浣滐紙瀹㈡埛绔?tracer 鏃ュ織灏鹃儴锛夛細

```text
BINDER_WRITE command=40406300 handle=6 code=0
BINDER_WRITE_RAW 40406300 00000006 00000000 00000000 00000000 00000000 00000010 00000000
```

鍗筹細瀹㈡埛绔妸璇锋眰鍙戠粰浜?**handle 6** 鐨勪唬鐞嗭紙涓嶆槸 SAMgr 鐨?0銆佷篃涓嶆槸 RS 涓昏繛鎺?1/2锛夛紝
涔嬪悗涓€鐩寸瓑鍥炲鐩村埌琚?20s 瓒呮椂鏉€鎺夛紙`CONNECT_PROBE_EXIT=124`锛夈€?
## 3. 鎺ㄨ

- 鏈嶅姟绔‘瀹炲缓浜?Surface 鐢熶骇鑰咃紙涓婁竴杞凡璇佸疄 `CreateSurfaceAsProducer` 琚皟鐢級锛?  瀹㈡埛绔篃鎷垮埌浜?producer 渚х殑 `Surface`锛圥roducerSurface锛夛紱
- 浣嗚姹傚搴旂殑**娑堣垂渚у璞?*锛坔andle 6 鎸囧悜鐨勮繙绔級娌℃湁缁欏嚭鍥炲锛氳涔堣瀵硅薄娌℃湁琚敞鍐?鎸傚埌鏈嶅姟锛?  瑕佷箞鎸佹湁瀹冪殑杩涚▼锛圧S锛夋病鏈夊湪瀵瑰簲绾跨▼涓婂鐞嗐€?
## 4. 涓嬩竴杞?
1. 浠?binder transaction log 纭 handle 6 鎸囧悜鍝釜 PID/鑺傜偣锛堟槸鍚?RS锛屼互鍙婅妭鐐瑰彿锛夛紱
2. 鑻ユ寚鍚?RS锛氭鏌?RS 鐨?binder 绾跨▼鏄惁瀛樻椿銆佹槸鍚﹀湪璇ュ璞′笂澶勭悊璇锋眰锛堝彲浠ュ湪
   `RSSurfaceHandler`/娑堣垂鑰呯浉鍏冲叆鍙ｇ敤姝诲惊鐜硶纭鏄惁琚皟鐢級锛?3. 鑻ユ秷璐逛晶瀵硅薄鏍规湰涓嶅瓨鍦紝璇存槑寤哄眰鏃跺彧寤轰簡涓€鍗婏紙producer 鏈夈€乧onsumer 娌℃寕锛夛紝
   闇€瑕佸洖鍒?`CreateNodeAndSurface` 鍐呴儴鎶?consumer 娉ㄥ唽鍒?RS 鐨?render node 涓娿€?
## 5. 鐘舵€?
- 璁惧锛氶浂鍒峰啓闆堕噸鍚紱瀹夸富 samgr(942)/composer(1194) 瀛樻椿銆?- 瀹為獙瀹わ細`h7-rs-connect-linked-probe` 鏄綋鍓嶆帰閽堬紙浼氶樆濉炲湪 RequestBuffer锛夈€?- 闈㈡澘鏃?H7 鐢婚潰锛岃Е鎽告湭寮€濮嬨€
---

## 6. 补充：另一轮里同样的请求收到 4 字节错误回复

在 capture 脚本的一轮里（`h7-txn-handle6-20261122/`），同一类请求的 binder 记录是：

```text
call  from <client> to <rs>  node 1586940 handle 2 size 88:0  -> reply size 4:0
call  from <client> to <samgr> node 1586562 handle 0 size 68:0 -> reply size 4:0
```

即这一轮里 RS（以及 SAMgr）对请求返回的是**4 字节错误码**，而不是挂起。
结合上一轮的“挂起”，说明同一套调用在不同轮次里表现不一致，很可能是**实验环境状态差异**
（SAMgr 权限门是否生效、RS 是否完整初始化）导致的。

这也提示：此前若干轮里出现的 4 字节回复，可能不只是“权限拒绝”，也可能是 RS 内部状态未就绪。
下一轮应固定一套“已知良好”的前置条件（先跑一次基线确认 token 非空），再做 RequestBuffer 实验。