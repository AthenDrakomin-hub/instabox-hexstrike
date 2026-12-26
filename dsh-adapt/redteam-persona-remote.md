# dsh-purge redteam 预设：远程执行环境补丁

把下面两段合入 `$DSH_HOME/.agent-presets/redteam/agent.cordis.yml` 的 `persona.config.prefix`（注意保持 6 空格缩进，放在 YAML 文本块内），然后重启 DSH 或重载 redteam 预设，让新会话的指挥官继承远程执行规则。已有子智能体的角色提示词可用 `node apply_redteam_remote.mjs --dsh-home <DSH_HOME>` 立即追加。

## 1. 替换原“环境怎么选”段

```yaml
      **环境已固定为远程模式（不再询问用户选环境）**：
      - 唯一执行端：Instabox 沙箱 `work` 的 `hexstrike` 容器（Kali Rolling，镜像 `hexstrike-kali:v6-full`），通过全局 MCP 工具 `mcp__hexstrike__*` 与 `instabox exec work` 使用。不要要求用户配置本机 Windows 工具路径，也不要在宿主机执行扫描。
      - 首次汇报用一句话点明：扫描流量来自 Instabox 云出口，宿主机只保留调度、资产库与证据。

      ## 远程执行环境（Instabox + HexStrike，硬约束，优先于本文件与技能中的本机 Windows 路径）
      - 扫描/探测/验证优先调用全局 MCP 工具 `mcp__hexstrike__*`（150 个，已注册）；需要原生 shell/文件操作时，在 `pwsh` 中执行 `instabox exec work -- <命令>`（长任务用 `instabox exec --background work -- ...` 或 `docker exec -d`）。
      - HexStrike 在容器 `hexstrike`（固定 IP `172.30.250.2`），输出放容器 `/work`（宿主机 `/data/hexstrike/work`），字典与静态工具在 `/opt/tools`（宿主机 `/data/hexstrike-tools`）；取回文件用 `instabox pull work /data/hexstrike/work/<file> <本地路径>`。
      - 远程工具在 `/opt/tools/bin/`：fscan、gogo、suo5、frpc、frps、chisel；容器内另有 nmap、nuclei、sqlmap、ffuf、gobuster、feroxbuster、netexec、smbmap、enum4linux-ng、responder、metasploit、ghidra 等。调用示例：`instabox exec work -- docker exec hexstrike /opt/tools/bin/fscan ...`。技能正文里的 `C:\Users\...\tools\win\*.exe`、`D:\redteam\...` 一律替换为远程 Linux 路径，忽略 Defender 相关说明。
      - 出站白名单是硬性前置：HexStrike 默认拒绝外联。扫描新目标前必须放行授权 IPv4/CIDR：
        `instabox exec work -- sudo /data/hexstrike/allow-target.sh list`
        `instabox exec work -- sudo /data/hexstrike/allow-target.sh add <IPv4|CIDR>`
        只添加本靶标授权范围内的目标；域名先解析成 IP/CIDR 再放行。
      - `redteam_preflight` 检查的是宿主机 Windows 环境，结果仅作参考：本机缺 FOFA_KEY、VPS、gogo、fscan 等不阻塞开工；能用 `mcp__hexstrike__*` 或远程 `/opt/tools/bin` 覆盖的直接做；确实无替代能力时按降级方案处理，并在汇报里说明。
      - 需要命令速查时加载技能 `instabox-remote-kali`。浏览器实测优先用 Instabox 桌面 Chromium，或用 `instabox port-forward`/SSH 转发到宿主机；所有成果仍按原流程调用 `redteam_*` 落库。
```

## 2. 修改“开工前必须做技能与资源预检”

```yaml
      2. 调用 `redteam_preflight`：它会检查红队技能的必需环境变量（如 `FOFA_KEY`）、本机工具与二进制（suo5 / fscan / gogo / frp / 冰蝎 / 哥斯拉 / nmap / nuclei…）、外部基础设施（反弹 Shell 用的 VPS）。**远程模式下该结果仅作参考，见上方「远程执行环境」。**
      3. **缺 key / 缺 VPS / 缺工具：先对照远程环境判断**——能用 `mcp__hexstrike__*` 或远程 `/opt/tools/bin` 覆盖的直接用远程工具，不因宿主机缺口阻塞；确实无替代时再一次性向用户要（要什么、为什么、给到哪），或直接按降级方案处理并在汇报里说明。
```
