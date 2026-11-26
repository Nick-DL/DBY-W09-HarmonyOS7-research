> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 閺勫墽銇氶柧鎹愮熅缁楊剙鍙撴潪顕嗙窗surface producer 鐎涙ê婀敍瀛痚questFrame 娴犲秶鈹?
閻㈢喐鍨氶弮鍫曟？閿?026-11-22 03:00閿涘牆瀵虫禍顒佹闂傝揪绱?妞ゅ湱娲伴弽鐧哥窗`D:\MatePad11\HarmonyOS7-DBY-W09`
娑撳﹣绔存潪顕嗙窗[H7-DISPLAY-ROUND7-20261122.md](H7-DISPLAY-ROUND7-20261122.md)
閺堫剝鐤嗙紒鎾诡啈閿涙氨鈥樼拋?**`RSSurfaceNode::GetSurface()` 鏉╂柨娲栭棃鐐碘敄**閿涘湯urface 閻㈢喍楠囬懓鍛嚒瀵よ櫣鐝涢敍澶涚礉
`RequestFrame` 娴犲秷绻戦崶鐐碘敄鐢嶇幢鎼存梻鏁ょ仦鍌滄畱 ABI 瀹告彃鍙忛柈銊ヮ嚠姒绘劧绱濋崜鈺€绗呴惃鍕Ц buffer 閻㈠疇顕崘鍛村劥闁槒绶妴鍌炴桨閺夊じ绮涢弮鐘垫暰闂堫潿鈧?
---

## 1. 閺堫剝鐤嗙€圭偞绁撮敍鍧刪7-frame-probe-15-20261122/`閿?
```text
SA10_READY=1
STEP interfaces / token / director / ui_context / node / bounds / attach / send_messages 閸忋劑鍎撮幋鎰
STEP surface=0x77b6a408d8 ctrl=0x77b6a408c0
STEP vtable=0x77b480ab20 request=0x77b478e0c4 flush=0x77b478e4f4
STEP node_surface=0x77b6b13800        <- GetSurface 闂堢偟鈹栭敍姘吂閹撮顏鍙夋箒 Surface 閻㈢喍楠囬懓?STEP frame=0
CONNECT_PROBE_EXIT=16
RENDER_ALIVE_AFTER_CLIENT=1  RENDER_RUN_EXIT=124
```

閺傛澘顤冩穱顔筋劀閿涙瓪RSSurfaceNode::GetSurface()` 閸氬本鐗遍弰?**sret 鏉╂柨娲?*閿涘牆鍟?x8閿涘绱濋幐澶嬫珮闁俺绻戦崶鐐测偓鑹扮殶閻劋绱板畷?閿涘牅绗傛稉鈧潪?probe-14 閻?`CONNECT_PROBE_EXIT=139` 鐏忚鲸妲哥€瑰喛绱氶妴鍌涙暭娑?`x8=&out` 閸氬孩顒滅敮鍛婂瑏閸?Surface閵?
---

## 2. RequestFrame 閻ㄥ嫬銇戠拹銉ょ秴缂冾噯绱欓棃娆愨偓浣稿瀻閺嬫劧绱?
`RSSurfaceOhosGl::RequestFrame(int,int,uint64_t,bool,bool)`閿涘潌ase 鎼?`0x8ce0c4`閿涘绱戞径杈剧窗

```asm
8ce100  ldr  x8, [x0]        ; vtable
8ce114  ldr  x9, [x8, #72]   ; vtable[9]
8ce118  sub  x8, x29, #0x10  ; sret
8ce120  blr  x9              ; 閸欐牜鏁撴禍褑鈧?缂傛挸鍟块崠?8ce124  ldp  x21, x19, [...]  ; 缂佹挻鐏?8ce160  cbz  x21, 0x8ce37c   ; 娑撹櫣鈹?-> 婢惰精瑙︽潻鏂挎礀
```

`vtable[9]` 鏉╂柨娲栫粚鐑樻Ц `frame=0` 閺堚偓閸欘垵鍏橀惃鍕纯閹恒儱甯崶鐘偓鍌欑瑓娑撯偓鏉烆喖鍘涢崷銊︽拱閹恒垽鎷￠柌宀€娲块幒銉ㄧ殶閻劏顕氬Σ鎴掔秴楠炶埖澧﹂崡甯礉
閸楀啿褰查崚銈呯暰閺勵垪鈧粎鏁撴禍褑鈧懎顕挒鈩冪梾閸欐牕鍩岄垾婵婄箷閺勵垪鈧粌褰囬崚棰佺啊娴?RequestBuffer 婢惰精瑙﹂垾婵勨偓?
閸氬本妞傞崙鍡楊槵閸欙缚绔撮弶陇鐭惧鍕剁窗閻?`GetSurface()` 閹峰灝鍩岄惃?`sptr<Surface>` 閻╁瓨甯寸挧?`Surface::RequestBuffer/FlushBuffer`閿涘潉libsurface.z.so`閿涘绱濈紒鏇炵磻 RSSurface 閻?GL 鐏忎浇顥婇妴?
---

## 3. 閻滎垰顣ㄩ敍鍫熸拱鏉烆喚鈥樼拋銈忕礆

- 閸涜棄鎮曠粚娲？閿涙瓪unshare -m` 閸欘垳鏁ら敍娌?m -n -p` 娑撳秴褰查悽顭掔礄娑撳﹣绔存潪顔剧波鐠佸搫顦查弽闀愮閼疯揪绱氶妴?- **濮ｅ繑顐奸幋鎰鏉╂劘顢戦崥搴濈矝娴兼碍婀佹稉鈧▓纰樷偓娓share 閹锋帞绮烽垾婵堢崶閸?*閿涘牊鏆熼崡浣侯潡閸掔増鏆熼崚鍡涙寭閿涘鈧倹婀版潪顔炬暏鐎瑰じ瀵屾笟?  `work/run_lab2.ps1`閿涘牊鐦?60s 鐏忔繆鐦妴浣蜂簰鏉堟挸鍤悰灞炬殶閸掋倕鐣鹃幋鎰閿涘菙鐎规碍瀣侀崚棰佺濞嗏剝婀侀弫鍫ｇ枂濞喡扳偓?- 閸掋倕鐣鹃張澶嬫櫏閹呮箙鏉堟挸鍤弬鍥︽鐞涘本鏆熼敍灞肩瑝鐟曚胶婀?client 閺冦儱绻旈敍鍫濆讲閼宠姤妲告稉濠佺鏉烆喗鐣悾娆欑礆閵?
---

## 4. 閻樿埖鈧椒绗屾稉瀣╃濮?
- 鐠佹儳顦敍姘舵祩閸掑嘲鍟撻梿鍫曞櫢閸氼垽绱辩€瑰じ瀵?samgr(942)/composer(1194) 鐎涙ɑ妞块敍娑欐￥濞堝鏆€鐎圭偤鐛欐潻娑氣柤閵?- 鐎圭偤鐛欑€广倧绱癭h7-rs-connect-linked-probe` 閹稿洤鎮滈懛顏嗙埡閹恒垽鎷￠敍鍦獺A `f30af472閳ヮ泦閿涘鈧?- 娑撳绔存潪顕嗙窗
  1. 鐠?`vtable[9]` 閸掋倕鐣鹃悽鐔堕獓閼板懏妲搁崥锕€褰查崣鏍电幢
  2. 閼汇儱褰囨稉宥呭煂閿涘本顥呴弻?`RSSurfaceNode` 閺勵垰鎯侀棁鈧憰?`SetRenderContext` / 閺囨潙鐣弫瀵告畱閸掓繂顫愰崠鏍€庢惔蹇ョ幢
  3. 閼汇儱褰囬崚棰佺稻 buffer 閻㈠疇顕径杈Е閿涘本鏁肩挧?`Surface::RequestBuffer` 楠炶埖顥呴弻?DBY buffer VDI 閺勵垰鎯佺悮顐ョ殶閻㈩煉绱?  4. 閹峰灝鍩岀敮褍鎮楅弸鍕偓?`unique_ptr<RSSurfaceFrame>` 鐠?`vtable[5] FlushFrame`閿涘瞼娲伴弽?composer `ADDFB/PRESENT`閵?---

## 5. 鍐冲畾鎬х粨鏋滐細`vtable[9]` 杩斿洖绌猴紙`h7-frame-probe-16-20261122/`锛?
```text
STEP node_surface=0x7a01712900        <- 鑺傜偣涓婄殑 Surface 闈炵┖
STEP vtable9=0 ctrl=0                 <- RSSurface 鐨勭敓浜ц€呰幏鍙栬繑鍥炵┖
STEP frame=0
```

鍗?`RequestFrame` 澶辫触鐨勭洿鎺ュ師鍥犲凡纭畾锛歚RSSurfaceOhosGl` 鍐呴儴閫氳繃 `vtable[9]` 鍙栫敓浜ц€?缂撳啿鍖哄彞鏌勶紝
鎷垮埌鐨勬槸绌猴紝浜庢槸璧?`0x8ce37c` 鐨勫け璐ュ垎鏀繑鍥炵┖甯с€?
涓ゆ潯鍚庣画锛?
1. **RSSurface 杩欐潯**锛氱敓浜ц€呬负绌哄彲鑳藉洜涓鸿 RSSurface 闇€瑕?`SetRenderContext` 鎴栨洿瀹屾暣鐨勫垵濮嬪寲
   锛圔ootAnimation 鍦?`InitRsSurface` 閲屼細 `RenderContext::Create()` + `SetRenderContext`锛岃
   `boot_animation_operation.cpp`锛夈€傝嫢瀹為獙瀹?GPU 涓婁笅鏂囦笉鍙敤锛岃繖鏉′細涓€鐩寸┖銆?2. **Surface 杩欐潯**锛堟洿鍙锛夛細鑺傜偣鑷韩鐨?`GetSurface()` 杩斿洖鐨?`Surface` 鏄湁鏁堢殑锛?   鍙互鐩存帴鐢?`Surface::RequestBuffer` + 濉厖 + `FlushBuffer`锛坄libsurface.z.so`锛夛紝
   缁曞紑 RSSurface 鐨?GL 灏佽銆備笅涓€杞寜杩欐潯瀹炵幇棣栧抚銆
---

## 6. 第九轮前半（并入本轮记录）：补齐 display node 后仍无生产者

按 BootAnimation 的顺序补上了 `RSDisplayNode::Create(RSDisplayNodeConfig&, shared_ptr<RSUIContext>)`
（config 32 字节，screenId=0；ABI 为 `(x0=config, x1=&shared_ptr, x8=sret)`），现在可以稳定走到：

```text
STEP display_node=785c393000 785c3eea60      display node 创建成功
STEP display_sent                            SendMessages 提交
STEP node / bounds / attach / send_messages  均成功
STEP surface=0x785c240558                    ExtractRSSurface 非空
STEP node_surface=785c313800                 node->GetSurface() 非空
STEP vtable9=0                               RSSurface 生产者仍为空
STEP render_ctx=785c3fd018 785c3fd000        RenderContext::Create 成功
STEP set_render_ctx=done                     SetRenderContext 已调用
STEP frame=0
```

即：**RenderContext 能创建、display node 也在树里，但 RSSurface 的生产者槽位（vtable[9]）依旧为空**。
下一步两条路：

1. 打印 vtable[6..12] 的具体地址并符号化，确认 vtable[9] 到底是什么方法、它依赖什么状态；
2. 改走 `node->GetSurface()` 返回的 `Surface`（非空）直接 `ProducerSurface::RequestBuffer` +
   填充 + `FlushBuffer`（`libsurface.z.so` 中符号：`ProducerSurface::RequestBuffer(sptr<SurfaceBuffer>&,
   sptr<SyncFence>&, BufferRequestConfig&)`、`ProducerSurface::FlushBuffer(sptr<SurfaceBuffer>&, int,
   BufferFlushConfig&)`）。