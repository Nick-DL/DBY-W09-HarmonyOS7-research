# HarmonyOS 7 on Huawei MatePad 11 (DBY-W09)

> 绪言：本仓库记录了 DBY-W09 尝试启动 HarmonyOS 7 的实验，目前在 DSH 和 Codex 上大约经历了 200 轮对话。
> 
> 本项目最初只参考了 GitHub 上在其他机型上其他研究移植原生鸿蒙的项目，并未借鉴同型号设备移植其他系统的经验。我自己没有相关技术能力，也没办法引导 AI 往合适的方向去开展研究。故目前对研究涉及的资料进行了整理，希望能提供有价值的帮助。

Research notes and source tools for running genuine HarmonyOS 7 components on the Snapdragon 865 MatePad 11. **This is unfinished research, not a working ROM or a flashable release.**

截至 2026-11-26 整理，最后一批实验记录为 2026-11-22。目标仍是：真实 H7 系统页出现在 DBY-W09 物理面板，实体手指改变页面，并保留同轮渲染、显示、输入证据。当前尚未达成。

**已经得到的实证：** 原生 H7 用户态与 Mesa/KGSL 离屏绘制；NativeWindow 跨进程缓冲交换；原版参数/窗口/屏幕服务注册；真实 RS 输出 CLIENT_BUFFER；原版 AccessToken 服务与进程身份查找。最后一项的权限正例仍失败。

**仍缺：** 真正 Settings/向导/桌面启动、最终缓冲到物理面板闭环、H7 输入到窗口派发与实体触摸验收。诊断图片、色块、自绘 OOBE、服务注册和缓冲元数据都不等于完成移植。

## 从这里开始

| 顺序 | 文档 | 用途 |
| --- | --- | --- |
| 1 | [项目总览](docs/01-OVERVIEW.md) | 架构、事实边界和完整验收 |
| 2 | [成果与证据](docs/02-FINDINGS.md) | 价值最高的突破及其证据范围 |
| 3 | [完整研究时间线](docs/03-TIMELINE.md) | 从启动链到当前服务链的演进 |
| 4 | [接手与复现](docs/04-REPRODUCING.md) | 自备供体、离线提取、编译入口 |
| 5 | [下一步与研究缺口](docs/05-NEXT-STEPS.md) | 优先实验、预期证据、备选路线 |
| 6 | [结论更正表](docs/06-CORRECTIONS.md) | 哪些旧推断已被后续实验修正 |
| 7 | [工具地图](docs/07-TOOL-MAP.md) | 首选代码和历史实验目录 |
| 8 | [报告入口](outputs/reports/00-START-HERE.md) | 107 份原有报告的分级、主题与时间索引 |

## 公开材料与本地材料

此工作树与原始大目录独立。保留研究源码、方法、历史报告、文件来源/哈希和小型结果摘要；不包含供体/设备镜像、提取 ELF/库/HAP、工具链、设备备份、内存/内核转储、原始日志、原生帧图像或生成的 Token 数据库。详见 [公开范围](docs/08-PUBLICATION.md) 与 [供体材料清单](manifests/donor-files.json)。

历史脚本按原 `work/` 层级保留以便对照，不是通用安装器。多数设备运行器依赖原实验根和早先暂存件。新接手者应先完成离线构建，再按接手文档逐级恢复运行环境。

## 本地起步

```sh
python tools/prepare_donor.py --help
python tools/prepare_donor.py --group build --root system=/path/to/extracted-system --apply
bash tools/build_vdi.sh
python tools/audit_public.py --tracked
```

Windows 可使用已准备的 ext4 容器：`--image system=D:/private/system.img --sevenzip "D:/path/to/7z.exe"`。原始 EROFS 不保证受 7-Zip 支持，应先在本地用 EROFS 工具解开后使用 `--root`。脚本不会下载固件、挂载文件系统或操作设备。

当前推荐的图形实现是 `work/graphics-vdi/prototype`；默认新构建始终启用 `DBY_NO_PANEL_COMMIT`。完成真实系统页之前，无需为了重复离屏测试增加设备重启。

## Git 与发布

仓库已在本地初始化；未配置虚构远程，未推送 GitHub。完成自己的账号、仓库和许可证选择后，可按 [发布步骤](docs/08-PUBLICATION.md#自行推送) 推送。代码来源及许可状态见 [NOTICE](NOTICE.md)。
