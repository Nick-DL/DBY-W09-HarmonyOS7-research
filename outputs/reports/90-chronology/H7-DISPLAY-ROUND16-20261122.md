> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 鏄剧ず閾捐矾绗崄鍏疆锛氭湇鍔＄鏂偣缁撴灉杩樹笉鍙俊

鐢熸垚鏃堕棿锛?026-11-22 05:10锛堝寳浜椂闂达級
椤圭洰鏍癸細`D:\MatePad11\HarmonyOS7-DBY-W09`
涓婁竴杞細[H7-DISPLAY-ROUND15-20261122.md](H7-DISPLAY-ROUND15-20261122.md)
鏈疆缁撹锛氭湇鍔＄鏂偣锛圕reateNode / CreateNodeAndSurface / RSRenderService::Init锛夊叏閮?0 鍛戒腑锛?浣?*杩炩€滃繀鐒舵墽琛屸€濈殑 Init 閮?0 鍛戒腑**锛岃鏄庤繖涓柇鐐归€氶亾鏈韩涓嶅彲淇★紝涓婁竴杞€滃懡浠ゆ病鍒版湇鍔＄鈥濈殑缁撹闇€瑕侀噸鏂伴獙璇併€?
---

## 1. 鏈疆璇曢獙

| 鏂偣 | 琛ヤ竵搴?SHA | 鍛戒腑 |
|---|---|---|
| `RSRenderPipelineAgent::CreateNode`锛?x565ac8锛?| `c2aa0a15鈥 | 0 |
| `RSClientToRenderConnection::CreateNode` thunk锛?x5241b4锛?| `cdef51ff鈥 | 0 |
| `RSRenderPipelineAgent::CreateNode` + `CreateNodeAndSurface`锛?x565ac8 + 0x57a9bc锛屽弻鏂偣锛?| `0b738ca7鈥 | 0 |
| `RSRenderService::Init`锛?x5c2b18锛?*蹇呯劧鎵ц**鐨勫鐓х偣锛?| `1dfe5d61鈥 | **0** |

瀵圭収杞噷 RS 姝ｅ父璺戝埌 `INIT/REG_HOTPLUG/MODES`銆乣SA10_READY=1`鈥斺€斿嵆 RS 甯︾潃鈥滄柇鐐瑰簱鈥濊窇瀹屼簡鍒濆鍖栵紝
鍗翠竴娆￠兘娌¤Е鍙戙€傝繖璇存槑鏂偣閫氶亾锛坱racer锛夋病鏈夌湡姝ｇ敓鏁堬紝鑰屼笉鏄€滀唬鐮佹病鎵ц鈥濄€?
## 2. 宸叉帓闄ょ殑鐜妭

- 缁戝畾纭疄鐢熸晥锛氬湪鍛藉悕绌洪棿鍐?`helper -b` 鍚庣敤 `sha256sum` 鏍稿浜?  `$ROOT/lib64/librender_service.z.so` = 琛ヤ竵搴?SHA `1dfe5d61鈥锛堜竴鑷达級銆?- 琛ヤ竵纭疄钀藉湪鍑芥暟鍏ュ彛锛歚0x5c2b18` 鍘熷瓧鑺?`7f2303d5`锛坄pacibsp`锛夛紝鏀规垚 `000020d4`锛坄brk`锛夈€?- 鏃?shadow 搴擄細`$ROOT/system/lib64/` 涓嬫病鏈夊悓鍚嶅簱锛屽彧鏈?`/lib64` 涓€浠姐€?
## 3. 涓轰粈涔?tracer 娌＄敓鏁堬紙寰呮煡锛?
- `process-step` 鍒嗘敮鍚姩 RS 鏃?*娌℃湁璁?`H7_MULTITHREAD=1`**锛堝彧鏈?samgr 鏃╂湡鎺㈤拡閭ｆ潯鍒嗘敮璁句簡锛夛紝
  `composer_syscalls` 鍗曠嚎绋嬫ā寮忓彧璺熼殢涓荤嚎绋嬶紱鑻?`Init` 鍦ㄥ埆鐨勭嚎绋嬫垨 tracer 鏈纭帴绠★紝灏变細婕忋€?- 鍙︽湁涓€娆℃渶灏忕幆澧冪洿璺戯紙鏃?tracer锛夊湪 `random_device got EOF` 澶?SIGABRT鈥斺€旇鏄庤繖涓渶灏忕幆澧冩湰韬繕缂虹偣涓滆タ锛?  涓嶈兘鐢ㄦ潵鍒ゆ柇 brk 鏄惁 live銆?
## 4. 涓嬩竴杞?
1. 缁?`process-step`锛堟垨鏂板姞涓€涓?`server-step`锛夎ˉ涓?`H7_MULTITHREAD=1`锛?2. 鍏堢敤 `RSRenderService::Init` 杩欑蹇呯劧鎵ц鐨勭偣楠岃瘉鈥滆兘鍛戒腑鈥濓紝鍐嶈В閲?`CreateNode` 鐨?0 鍛戒腑锛?3. 鑻?multithread 浠嶄笉鍛戒腑锛屾敼鐢ㄢ€滃嚱鏁板叆鍙ｆ敼鎴愭寰幆/鑷櫡 + 鐪嬭繘绋嬫槸鍚﹀崱浣忊€濈殑鏃佽瘉娉曪紝
   鎴栫粰 RS 寤轰竴涓笓闂ㄧ殑銆佸甫瀹屾暣 /dev 缁戝畾鐨勫皬鍨?tracer 杞銆?
## 5. 鐘舵€?
- 璁惧锛氶浂鍒峰啓闆堕噸鍚紱瀹夸富 samgr(942)/composer(1194) 瀛樻椿銆?- 瀹為獙瀹わ細`h7-process-screen-render-service.so` 鐩墠鏄?`RSRenderService::Init` 鏂偣搴擄紙`1dfe5d61鈥锛夛紝
  鍙奖鍝?process-step 闃舵銆?- 闈㈡澘鏃?H7 鐢婚潰锛岃Е鎽告湭寮€濮嬨€
---

## 6. 补充：多线程 tracer 试验与回滚

- 给 `process-step` 的 RS 启动加上 `H7_MULTITHREAD=1` 后：RS **既没有输出也没有注册 SA10**
  （`render-permission-run.log` 为空、`SA10_READY=0`、`RENDER_RUN_EXIT=124`），说明多线程 tracer 在
  RS 这类多线程进程上会卡住/漏处理断点。
- 已回滚多线程设置；`h7-process-screen-render-service.so` 已还原为原始 `librender_service.z.so`
  （SHA `63d8e82f…`）。
- 结论：**服务端断点这条观测通道暂时不可用**，不能据此判断 CreateNode 是否被调用。
  下一轮要么换观测手段（如把函数入口改成死循环看进程是否卡住、或用 binder 层证据），
  要么直接转 B 路线（H7 display composer HDI + buffer VDI）。