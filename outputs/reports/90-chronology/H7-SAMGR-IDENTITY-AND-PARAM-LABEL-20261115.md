> 历史研究快照。文中的“当前”“下一步”及授权条件只对应当时；最新结论见 [阅读入口](../00-START-HERE.md)。

## SAMgr 实机身份与参数文件标签

隔离参数服务建立 socket 后，PID 19005 的 donor SAMgr 四组 UID/GID 均为 5555，附加组为 1000、1065、3009、5555，实际 SELinux 域仍为 u:r:magisk:s0。专用 Binder 的管理者注册 ioctl 返回 0。当前运行的内核审计记录显示，param-only-init 在 sda40 创建的 bootevent 参数文件使用供体标签时触发 enforcing 的 filesystem associate 拒绝，目标文件系统标签为 u:object_r:labeledfs:s0。该事件在此前多次运行中复现。它证明参数文件标签在当前隔离运行方式下存在独立的兼容缺口，尚未证明它是 SetParameter -14700103 的唯一原因。参数进程与 SAMgr 此轮均为临时启动，无重启、无分区刷写。
