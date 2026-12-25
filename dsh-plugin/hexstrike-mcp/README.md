# HexStrike MCP bridge for DeepSeek Harness

把运行在 Instabox `work` 沙箱里的 HexStrike AI MCP v6.0 以 stdio MCP 的方式接入 DSH，工具以 `mcp__hexstrike__*` 命名空间注册（150 个工具）。

## 工作方式

`cordis.patch.yml` 插入一个 `@deepseek-ai/dsh-mcp-client` 条目，它的 stdio 子进程是：

```text
instabox.exe ssh work -- sudo docker exec -i hexstrike hexstrike_mcp --server http://127.0.0.1:8888
```

- 使用本机 `instabox` CLI 的登录态，不需要把 Instabox API Key 或 HexStrike token 写进配置。
- `hexstrike` 容器的 REST API 只在容器内 `127.0.0.1:8888` 监听，无公开端口。
- 容器重建会断开这条连接，DSH 的 `dsh-mcp-client` 会自动重连。
- `toolCallTimeoutMs` 设为 10 分钟，适配 nmap/nuclei 等长任务；HexStrike 自身的请求超时为 300 秒。

## 安装

1. 复制本目录到 DSH 可读的本地路径，例如 `C:\Users\<USER>\Desktop\hexstrike-mcp`。
2. 编辑 `cordis.patch.yml`，把 `command` 改为本机 `instabox.exe` 的绝对路径（`where.exe instabox`）。
3. 在 DSH 插件管理页添加本地目录，或通过 plugin-studio RPC：

```text
POST http://<dsh-host>:3080/plugin-studio/rpc?method=installBundle&args=["C:\\Users\\<USER>\\Desktop\\hexstrike-mcp",{"enabled":true}]
```

4. 安装成功后（`application: applied`），会话工具中出现 `mcp__hexstrike__*`。可用以下调用验证：

```text
mcp__hexstrike__display_system_metrics()
mcp__hexstrike__nmap_scan(target="127.0.0.1", scan_type="-sV", ports="8888")
```

卸载：

```text
POST http://<dsh-host>:3080/plugin-studio/rpc?method=removeBundle&args=["@local/hexstrike-mcp"]
```

## 前置条件

- 沙箱 `work` 已按仓库根 README 部署，容器 `hexstrike` 处于运行状态。
- 本机已安装并登录 `instabox` CLI，`instabox ssh work -- echo ok` 可用。
- DSH 已包含 `@deepseek-ai/dsh-mcp-client`（自带）。
