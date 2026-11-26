# 当前连续工作入口（2026-11-07）

用户要求持续工作，直到可刷入才提醒。已调用 create_goal，目标仍 active，不能提前 complete。只使用 D:\MatePad11\HarmonyOS7-DBY-W09；绝不读写 C 盘旧项目。无子代理授权。现有 root su --no-pty 可自动使用。

## 本轮重要结果

- GPU成功：gpu-offscreen-findings.md、gpu-offscreen-device.txt。H7 libc和43个库+固定hmos2sweet Mesa，在原厂4.19内核经KGSL绘制，FD650、GLES3.2、红色像素正确、退出0；没有DRM/屏幕控制。Mesa3个文件git blob SHA已对树验证。
- 实际触发过一次内核panic自动重启：新建binderfs成功，umount时refcount下溢。Blackbox明确调用链。设备已自动恢复，boot_completed=1。见 binderfs-kernel-defect.md。旧内核禁止重复binderfs创建/清理，测试脚本已禁用。不能只“不卸载”规避，namespace销毁仍触发。独立Binder路线需先修复。
- 补丁 work/kernel-patches/0001-binderfs-control-refcount.patch，对应2020上游fix。已应用到WSL /var/tmp/matepad11-kernel4-reference，binderfs.o编译通过。没有部署内核。
- 完整内核构建正在推进：原配置缺Huawei extract-cert工具。独立compilecheck配置使用新生成签名key，因此**不兼容OEM签名模块，非可刷内核**。新版Clang错误和QCA include路径通过build脚本处理。不要关闭签名来假装解决。当前输出 /var/tmp/matepad11-kernel4-compilecheck，源码仍上述路径。脚本build_kernel_compilecheck.sh，日志outputs/wki-donor-audit/kernel-compilecheck.log。
- 日志hilogd在独立chroot运行，query正常、writer延后20秒返回85；但读不回记录。缺省buffer指针为空，-G512K之后日志确认分配512KiB，仍无记录。参数服务缺失未解决。挂载独立PID namespace的proc也未解决。仅proc，不sysfs、不Binder、不hostdata。run_hilog_roundtrip.ps1约30sec后主动结束daemon。
- 存储：/data/local/tmp为fscrypt v0；/data根与新建/data/h7-port-test-store无策略(-61)。未改加密或密钥。cust6MiB已loop只读EROFS挂载/读/卸载通过。完整system镜像正推送专用目录，脚本复算hash后rename，准备实际EROFS/sha读取测试。见storage-loop-design.md。

## 待收取的工具会话

- exec session 81220：kernel compilecheck，需 write_stdin 收尾并检查日志实际错误；不要凭shell退出0认定构建成功（外层Get-Content遮住返回码）。
- exec session 66731已完成成功：system.img设备hash一致，文件无加密标志。随后完整system只读EROFS loop挂载/读取init和musl/卸载均通过，两个ELF hash与本地一致。见device-system-image.json、erofs-system-mount-device.txt。无需重传或重测这部分。

## 接下来可推进

最近续跑已增加8个vbmeta相关分区的只读备份，长度及设备/本地SHA256一致：outputs/baseline-20261107/boot-verification-manifest.json，脚本backup_boot_verification.py；没有写设备分区。构建71164仍活跃（检查时正在编译QCA对象），不要重启它。此前长ps参数输出过大，后续只取comm/pid或限字段。

最新续跑：53446已终止，wcslen已消失，仍有GSI CRC缺失及unix_gc_lock双导出。确认union定义本身packed，已仅移除参数使用处冗余__packed，并删除garbage.c重复导出（保留定义处scm.c导出）；补丁0002-export-build-fixes.patch，fix_kernel_exports.py可复现。新的构建会话见本轮工具结果，需收尾。hilog绑定随机设备后EOF消失，但参数workspace存在仍读不回日志（latest-device记录更新），不能标记闭环通过。

本次续跑：原构建81220已终止；实际两个链接错误wcslen和__crc_gsi_write_channel_scratch ABS32。fix_kernel_link_build.py已添加CIFS smb2pdu.o专用-fno-builtin-wcslen并切换GNU aarch64 ld，新的构建session53446待收取。日志仍kernel-compilecheck.log。
参数workspace后hilog重测发现random_device EOF：GPU实验留下/dev/urandom普通空挂载点，未绑定设备时被误读。已修改hilog_proc_namespace.sh绑定urandom/random/null/zero，并修改run_hilog_roundtrip.ps1使用该私有namespace wrapper；尚待运行验证。不要把这个EOF归因参数workspace。该脚本需要设备h7-private-mount-exec存在。

新进展：param_workspace_probe.c 调用供体libc InitParamWorkSpace(0,&ops) 在隔离根/dev/__parameters__创建workspace，实机返回0退出0，日志param-workspace-device.txt。尚不等于参数socket服务已运行。可检查产物并验证跨进程读取，再继续hilog实验。
kernel compilecheck现在到最终链接，日志末尾undefined symbol wcslen；完整错误名已提取kernel-link-errors.txt。session81220可能已终止，先收尾，不要重启未确认进程。

1. 完成system镜像挂载校验（私有mount namespace + private_mount_exec；只读，不创建binderfs），读取供体init/libc并与电脑hash比对。
2. 完成kernel compile feasibility，不把generated key配置当生产候选；原厂闭源驱动/签名与重编兼容性仍缺验证。
3. 参数服务：完整源码 work/openharmony-init-reference 已clone，commit970d25f5bda91afa7e02fce69d134b716d0b141d。services/init/main.c需PID1，--second-stage跳过first-stage；standard/init.c会加载SELinux插件/参数等，不能盲跑。考虑只创建独立参数workspace harness，libc导出 InitParamWorkSpace(int onlyRead,const PARAM_WORKSPACE_OPS*)，结构见services/param/include/param_common.h；写服务函数在init内部，libsystemparam只有client API。
4. 继续早期启动/存储/恢复验证。用户尚未授权实际刷写，本目标是到可刷入时提醒；禁止提前刷入。原厂boot+独立ramdisk加载关系、冷启动F2FS读取、早期ADB/日志、H7服务/Binder/签名仍需证据。

## 技术注意

adb远端必须保留su -c内层引号，否则只有第一条命令root。Android Toybox mount字符设备bind误判loop；private_mount_exec -b source target使用mount syscall解决。helper先unshare -m后将根传播设MS_REC|MS_PRIVATE再exec；不在宿主namespace运行。
首次GPU helperbind失败没有写块设备；成功GPU实验仅kgsl、ion、null/zero/random，独立proc，无DRM节点。
GitHub git传输时断时通；raw.githubusercontent下载成功。hmos2sweet-reference是partial no-checkout clone，checkout曾失败；实际Mesa文件在work/mesa-reference。
最新记录outputs/wki-donor-audit，历史README有过时段落但开头标注历史；新结论分别记录，不要把历史没有重启应用到本轮。

最新续跑：71164已失败终止，仍GSI CRC。通过diagnose_gsi_crc.py重新预处理并genksyms -w -D定位到packed类型使用语法解析失败。fix_gsi_packed_uses.py与补丁0003移除GSI头/源码中类型使用处冗余packed，保留所有定义的packed；现在生成__crc_gsi_write_channel_scratch=0x927ac8a6。重新完整编译已启动，见最新工具session。仍有部分genksyms语法诊断，需后续核查，不可声称ABI兼容。build外层现在保存实际退出码，不再被Get-Content遮盖。

已按用户要求制作正式接手文档：项目根 AGENT_HANDOFF.md，涵盖路线、证据、事故、假设、刷入门槛及下一步。构建94640在制作文档时轮询仍活跃。接手优先读该文档，本文旧追加段落仅作历史。

交付前最终核验94640成功退出0，Image.gz 22245743字节，sha256 3e9b48c1ae49bae8d2609e6fc1cf8ae29b2bf0a74e42e2e94938e54a4115e984，详见AGENT_HANDOFF.md第13节。

最新续跑完成编译产物归档及11原厂模块CRC比较，全部有差异；见AGENT_HANDOFF第14节及module-abi-findings.md。94640已成功终止，不再轮询。下一步调查module_layout共同CRC差异、源树模块可重建性及真实签名格式。

最新续跑modules20325成功，9ko已生成未加载。修复objcopy默认原地重写导致本地签名丢失的问题，已重新导出并审计，15文件hash复核一致；11ko均标准签名。接手看AGENT_HANDOFF第15节。

用户要求停止交接，goal已paused，不再研究。最新9模块归档及依赖检查见AGENT_HANDOFF第16节；无活动构建，无刷写。
