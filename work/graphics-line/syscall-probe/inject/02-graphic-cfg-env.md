# 注入方式 B：在 overlay 的 graphic.cfg 里给 render_service 加 env

适用：只想对 render_service 生效（其它服务完全不加载探针），或方式 A 受环境变量传递限制时。

## 1) 目标 cfg

供体 `/system/etc/init/graphic.cfg` 中已有：
```json
{
    "services" : [{
            "name" : "render_service",
            "path" : ["/system/bin/render_service"],
            "critical" : [1, 5, 60],
            ...
```
H7 init 的 `ParseOneService` 支持 `env` 字段（源码里有
`Failed to get env for service %s` 字符串），格式为字符串数组 `"K=V"`。

## 2) 插入片段

在 `"path"` 之后插入一行（保持 JSON 合法，注意逗号）：
```json
"path" : ["/system/bin/render_service"],
"env" : ["LD_PRELOAD=/rdtrace.so"],
"critical" : [1, 5, 60],
```

## 3) 写入方式（三选一）

1. **preinit 里重写 overlay upper 副本**（现有 `override_cfg_drop()/patch_init_cfg()` 同一机制）：
   读取 `/usr/system/etc/init/graphic.cfg`，在 `"path" : ["/system/bin/render_service"],`
   行后插入上面的 env 行，写入 `/mnt/ovl/upper/system/etc/init/graphic.cfg`；
   注意现有 helper 有 32KB 单次读截断风险（graphic.cfg 约 3KB，此处安全）。
2. **启动前在宿主侧准备 overlay upper**：如果流程允许把文件预放进 upper 目录，
   直接放修改后的 `graphic.cfg` 到 `/mnt/ovl/upper/system/etc/init/graphic.cfg`。
3. 用 `tests/` 里的方式在镜像构建阶段预置（若后续把 overlay 内容做成静态文件）。

改完必须校验 JSON：
```bash
python3 -c "import json;json.load(open('/path/to/graphic.cfg'));print('json ok')"
```

## 4) 验证

- 重启后日志中应出现 `F=L ... cmd=/system/bin/render_service`；
- 若 `graphic.cfg` 被解析失败，init 会打印 `Service error ... parse config error.`，
  日志里没有 rebuild 的 render_service 服务（或服务字段丢失），需检查 JSON/字段。

## 5) 与方式 A 的差异

| | A（init env） | B（cfg env） |
|---|---|---|
| 生效范围 | 所有动态服务（探针内部再过滤） | 仅 render_service |
| 改动点 | preinit C 代码 + ramdisk 文件 | overlay cfg 文本 |
| 风险 | 无 cfg 风险；其它服务多一次 constructor | cfg JSON 写坏会导致服务解析失败 |
| 推荐 | ★ 首选 | 备选/需要严格单服务隔离时 |
