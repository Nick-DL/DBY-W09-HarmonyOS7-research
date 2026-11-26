> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

# H7 原版窗口/屏幕服务与真实 compositor 输出

日期：2026-11-22。项目 `D:\MatePad11\HarmonyOS7-DBY-W09`；本轮目录 `work/window-service-audit-20261122`。
前序：[真实原生GL像素](H7-NATIVE-GL-PIXELS-20261122.md)、[参数监听服务](H7-PARAM-WATCHER-RS-LIVENESS-20261122.md)。

## 已实测结论

**原版SA4606、SA4607在同一进程注册成功，真实SAMgr查询均取得非空服务对象。ScreenSessionManager已经驱动RS创建真实图层，提交LAYER_BUFFER，进行PREPARE，并给DBY composer提供两次真实CLIENT_BUFFER。**

在这一新路径中暴露并修复了自有VDI CreateLayer的错误C ABI。修复后带/不带ptrace的两轮均运行到预设65秒观察上限，各13次watchdog任务派发；不再出现原来的CreateLayer SIGSEGV。提交停在明确的PANEL_COMMIT_DEFERRED保护分支，没有接管正常Android面板。

完整目标仍未达到：未启动真正Settings/开机向导/桌面，未显示系统页到物理面板，未完成实体手指改变页面。服务对象与compositor缓冲区元数据不能替代这些验收。

## 原版窗口服务的实际来源

供体没有在已检查镜像的普通库路径中提供旧profile所写的libwms.z.so。本轮验证使用的是原版libsms.z.so中的MockSessionManagerService；它是供体生产组件，不是本项目编写的mock。

- libsms.z.so：system.img的system/lib64/platformsdk，429792字节。
- 构造函数0x489fc在0x48a48传入SystemAbility id=0x11fe（4606）。
- 原版RegisterMockSessionManagerService方法0x59614；其中0x5970c调用MakeAndRegisterAbility，0x597bc调用Publish。实机返回true。
- 原版libscreen_session_manager.z.so与上述模块同进程运行，SA4607实机可查询。

`w.json`是从原版foundation profile挑选4606/4607条目形成的最小实验profile，process仍为foundation；4606的libpath明确指向libsms.z.so。并非仅更换一个文件名就假定服务可用：启动器主动调用了其真实注册方法，随后用实际Binder查询验证。

`window_core_bootstrap.cpp`复用原框架初始化/运行序列：GetInstance → InitSystemAbilityProfiles → 原版4606注册 → CheckSystemAbilityManagerReady → 原版Run → StartTimedQuery → JoinWorkThread。窗口、屏幕对象及IPC处理都由供体代码提供。

框架内部函数位置仅针对本轮已核对的libsystem_ability_fwk.z.so：SHA256 f6dba90599065867e904a2fdef83b8be0bde20c4a0c938a2b95051e9177f2d20，Run=0x17de0，StartTimedQuery=0x18014；主机与设备哈希一致。更换供体时需重新核对，不能当作稳定SDK接口。

已验证注册/发布及屏幕服务触发RS工作的路径；尚未验证一般应用主窗口创建、SceneBoard会话、窗口输入派发等完整功能。服务启动使用既有隔离实验Native Token及私有SAMgr/RS兼容副本，不能据此声称原版安全/身份链全部完成。

## VDI 崩溃根因与修复

首次启动屏幕服务后，RS处理真实RSLayerTransactionData，经RSRenderComposer/HdiOutput/HdiLayer/DisplayComposerService进入CreateLayer。SIGSEGV停在自有VDI的ELF VA0x129ec：`str w11,[x3]`。

旧生成器把HDI层的额外cacheCount误认为下沉至VDI的zorder，生成四参数CreateLayer，向并不存在的第四个输出参数写入。实际WKI服务在0x205fc–0x20608只传：

```text
w0 = displayId
x1 = LayerInfo地址
x2 = layerId输出地址
blr [VDI表+0xc8]
```

cacheCount随后由服务自己的DeviceCache::AddLayerCache消费，不是VDI的z-order。SetLayerBuffer的原始lambda也已核对：0x31ee8–0x31efc只向VDI表+0x120传display、layer、buffer、fence四参数。

已修正：

```c
CreateLayer(uint32_t display, const LayerInfo *info, uint32_t *layerId);
SetLayerBuffer(uint32_t display, uint32_t layer, const BufferHandle *buffer, int32_t fenceFd);
```

CreateLayer初始zorder设为0，后续独立SetLayerZorder处理排序。未伪造成功对象或绕过数据拷贝/校验。

修改文件：

- `work/graphics-vdi/prototype/tools/gen_composer_abi.py`：纠正两项原型；SERVICE输入从旧WSL临时挂载改为项目内实际WKI库，防止读取陈旧参考。
- `prototype/include/composer_c_abi.h`及`prototype/src/composer_stubs.inc`：由生成器重建。
- `prototype/src/composer_dby.cpp`：匹配真实参数、输出和fence类型。
- `prototype/README.md`：顶部加入当前已验证ABI，旧内容保留为历史。

旧源代码/头文件/生成器备份保存在本轮目录的before-layer-abi文件中，旧build-soft-vsync-timed产物保留。不要重新引入旧“H7新增zorder/usage/damages参数”的假设。

新构建 `work/graphics-vdi/prototype/build-layer-abi-20261122/libdisplay_composer_vdi_impl.z.so`，SHA256 **bbd201b51af0ab678d7cacc37f32931bd7514f4895ed150b66e7f420d395b6af**。仍启用DBY_TRACE、DBY_SOFTWARE_VSYNC、DBY_NO_PANEL_COMMIT。与旧构建相比导出符号集合完全相同。实际原版调用与完整同轮运行验证了这次ABI修正；导出清单本身不能证明调用参数正确。

## 运行结果

| 轮次 | 4606/4607查询 | RS结束 | watchdog派发 | compositor输出 |
| --- | --- | --- | ---: | --- |
| window-core | 均非空 | 139，CreateLayer SIGSEGV | 2 | 未越过CreateLayer |
| window-layer（故障观测器） | 均非空 | 124，预设65s到期 | 13 | 2次CLIENT_BUFFER、2次提交保护 |
| window-direct（无ptrace） | 均非空 | 124，预设65s到期 | 13 | 2次CLIENT_BUFFER、2次提交保护 |

直接运行的关键日志：

```text
CREATE_LAYER a=1 b=640 c=a00 d=c e=0 f=0
LAYER_BUFFER a=1 b=640 c=a00 d=c e=1900 ...
PREPARE ...
CLIENT_BUFFER a=640 b=a00 c=c d=1900 e=fa0000 ...
PANEL_COMMIT_DEFERRED ...
```

Trace字段为十六进制：1600×2560，format=12，stride=6400，size=16384000。两个buffer均走到提交入口。尚未读取这两个最终合成buffer的像素内容，也未证明其中存在Settings UI。前轮三张原生GL诊断素材像素仍是独立证据；不能将其自动等同于本轮最终compositor内容。

故障观测器只跟踪新fork的隔离RS及其线程，未附加宿主samgr/composer。首个SIGILL随后被原进程处理，不是最终终止故障；需继续记录到真正SIGSEGV。最终正式入口为不带ptrace的window-direct，避免依赖调试器行为。

## 当前复测入口与材料

```powershell
& 'D:\Program Files\platform-tools\adb.exe' -s DEVICE_SERIAL_REDACTED shell "su --no-pty -c 'unshare -m -f /data/local/tmp/h7-private-mount-exec /system/bin/sh /data/local/tmp/h7-window-service-audit-20261122/run_window_direct_foreground.sh > /data/local/tmp/h7-window-service-audit-20261122/window-direct-run.out 2>&1'"
```

- window_core_bootstrap.cpp / build_window_core.sh / w.json：原版同进程服务启动。
- build_layer_abi.sh：生成修正ABI并构建当前no-panel软件VSync composer。
- run_window_direct_device.sh / run_window_direct_foreground.sh：首选复测入口。
- window-direct-{core.log,ready.log,rs.log,composer.log,hilog.log,run.out}：同轮完整证据。
- window-library-manifest.json：47个原版窗口/屏幕库及缺失依赖，约27MB，来源哈希逐项保存。
- framework-match.json / window-progress-summary.json / postflight-window-20261122.json：内部框架匹配、对照汇总和设备结束状态。
- window-fault-all-rs.log：实际SIGSEGV寄存器、栈和映射；symbolize_trace.py可用原供体符号解读。其CreateLayer调用栈是本次改动的依据。

源文件/旧构建与结果目录同时存在；后续涉及图层的实验应选用新的composer-layer-abi.so，不要使用旧timed构建复现错误参数。最终recovery提交仍需独立核实同步、格式/导入、CPU复制或原生buffer路径及恢复；本轮没有物理提交结论。

## 系统页面阶段的下一步

新增 `work/ability-service-audit-20261122`，已准备原版SA3503 AccessToken profile、service库、access_token.cfg/appspawn.cfg，并整理BMS/AMS/AppMS/DataObs/CES及appspawn/aa的90库依赖闭包，约45.8MB。清单ability-library-manifest.json明确还依赖本轮window-lab的47库与既有运行根。

这些Ability材料尚未推送或启动；仅DT_NEEDED闭包不证明动态模块、资源/证书、账户、原生Token数据库或appspawn运行环境齐全。不能直接执行原init配置中的cgroup/挂载命令。后续按独立实验根和实际缺失配置补齐。

接下来优先验证原版AccessToken服务3503，再合并foundation的BMS401、AMS180、AppMS501及appspawn启动真正Settings本地页。启用真实Token服务后，应核对该服务提供的nativeToken及其权限映射，不能假定当前借用实验Token在新数据库中有效。保留原生ArkUI/系统页直接运行所需的最小路径研究，按具体接口减少不必要服务。

图形链现在已有两条实证：真实H7原生GL画布可读回像素；原版屏幕/窗口服务可以驱动RS输出真实CLIENT_BUFFER。继续以真实系统页为目标，随后合并recovery双plane上屏与触屏输入。不要以后台合成buffer、诊断图片或服务对象代替可交互系统界面。

本轮零重启、零分区刷写、零正常面板接管。Binder仍1e4:6，恢复root:root0600；boot_id未变，宿主samgr942与QTI composer1194存活；无残留本轮window_core/render_service/param_watcher。4项关键传输文件主机/设备哈希一致。
