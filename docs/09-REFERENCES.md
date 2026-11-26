# 参考项目与来源

| 来源 | 采用的经验/研究方向 | 本仓库处理 |
| --- | --- | --- |
| [AnyHarmonyOSNext / anyhmos_xiaomi_sheng](https://github.com/AnyHarmonyOSNext/anyhmos_xiaomi_sheng) | 小米平板 H7/NEXT 适配与平板供体经验线索 | 仅引用，不视为 DBY 已验证支持 |
| [Janlaywss / SM-G986N-Rom-Space](https://github.com/Janlaywss/SM-G986N-Rom-Space) | H6 composer C bridge/显示接口研究 | 历史生成器参考；H7 VDI 参数必须实测 |
| [robyy10 / DBY-W09](https://github.com/robyy10/DBY-W09) | 本设备 HMOS3 内核编译修复 | 不附整个源码；compilecheck 不等于可刷 |
| [yunsmall / DBY-W09_kernel_hack](https://github.com/yunsmall/DBY-W09_kernel_hack) | DBY 内核模块与签名研究线索 | 本项目模块匹配仍须独立核对 |
| [MatePad11 Tool Kit](https://github.com/fanyantao4110/HUAWEI_MatePad11_Tool_Kit_GUI) | 设备工具/备份恢复研究资料 | 不分发工具二进制或设备备份 |
| [hmos2sweet](https://github.com/tsryzenstech/hmos2sweet) | 项目使用的 Mesa/KGSL 路线参考，具体来源以本地历史清单为准 | 不打包 Mesa ELF；链接若变动按报告来源追溯 |
| [OpenHarmony startup_init](https://github.com/openharmony/startup_init) | init、参数服务与启动身份流程 | 同源参照，不代表商业供体完全一致 |
| [security_access_token](https://github.com/openharmony/security_access_token) | NativeToken 结构/SDK crossIpc 等行为参照 | 原版 WKI ELF 与实测优先 |
| [SAMgr](https://github.com/openharmony/systemabilitymgr_samgr) | 服务注册/代理/权限研究 | 不用新 master 推断旧供体 ABI |
| [Linux DMA-BUF](https://docs.kernel.org/driver-api/dma-buf.html) | fd 共享与 CPU 同步接口 | 以 DBY 实际驱动行为验收 |

本表记录项目实际讨论的参考方向；没有在 2026-11-26 对这些仓库当前可用性、许可和最新进度逐一复核。不要把链接表当作兼容承诺。
