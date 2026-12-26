# Instabox HexStrike MCP

在 [Instabox](https://instabox.sh/) 云沙箱的 Kali Rolling 容器中运行 **HexStrike AI MCP Agents v6.0**，并通过本地 MCP 桥接插件把 150 个 `mcp__hexstrike__*` 工具接入 DeepSeek Harness（DSH）等 MCP 客户端。

部署脚本同时解决三件事：**把 Docker/containerd 数据迁到持久盘 `/data`**、**用派生镜像扩展大工具**、**用两层 iptables 护栏限制容器外联与容器到宿主机的探测**。

## 特性

- **Kali 官方包**：基于 Kali Rolling 的 `hexstrike-ai` 包（HexStrike AI v6.0，`hexstrike_server` + `hexstrike_mcp`）。
- **持久化优先**：Docker 数据在 `/data/docker`，containerd 在 `/data/containerd`，扫描输出在 `/data/hexstrike/work`，大型字典/静态工具在 `/data/hexstrike-tools`。
- **固定网络身份**：容器固定使用 `hexnet` 网络的 `172.30.250.2`，重建容器后防火墙规则仍能精确命中。
- **出站白名单**：`DOCKER-USER -> HEXSTRIKE-EGRESS`，仅放行 `ESTABLISHED,RELATED` 和白名单 IPv4/CIDR，其余丢弃。
- **宿主 INPUT 隔离**：`INPUT -> HEXSTRIKE-HOST-GUARD`，阻断容器探测宿主机网关、eth0 及宿主本地服务。
- **systemd 持久化**：`hexstrike-egress-firewall.service` 随 Docker 启动自动重放规则。
- **DSH 桥接插件**：`dsh-plugin/hexstrike-mcp` 通过 `instabox ssh work -- docker exec -i hexstrike hexstrike_mcp` 走 stdio MCP，不暴露容器端口。
- **dsh-purge 演练台适配**：`mcp__hexstrike__*`（150 工具）作为默认远程执行器；角色提示词、`instabox-remote-kali` 技能、白名单 helper 与远程 Linux 工具（fscan/gogo/suo5/frp/chisel）已就绪。
- **不依赖 `docker commit`**：用 `FROM hexstrike-kali:v6` 派生子镜像，通过 `IMAGE=...` 秒级切换与回退。

## 架构

```text
MCP client (DeepSeek Harness / DSH)
        │  stdio MCP
        ▼
dsh-mcp-client ── instabox ssh work ──► docker exec -i hexstrike hexstrike_mcp
                                                   │ HTTP 127.0.0.1:8888
                                                   ▼
Instabox VM "work" (Debian 13)
  └─ Docker network hexnet 172.30.250.0/24
       └─ container hexstrike (172.30.250.2)
            ├─ /work       <- /data/hexstrike/work
            └─ /opt/tools  <- /data/hexstrike-tools
  ├─ /data/docker       (Docker data-root)
  └─ /data/containerd   (containerd root, overlayfs snapshots)
```

防火墙数据流：

```text
container 172.30.250.2
  ├─ 外联目标 IP ──► FORWARD ─ DOCKER-USER ─ HEXSTRIKE-EGRESS
  │                   ├─ ESTABLISHED,RELATED        RETURN (允许)
  │                   ├─ 匹配 firewall-allow.list   RETURN (允许)
  │                   └─ 其他                       DROP
  └─ 宿主地址 ────► INPUT ─ HEXSTRIKE-HOST-GUARD
                      ├─ ESTABLISHED,RELATED        RETURN
                      └─ 其他                       DROP
```

## 目录结构

```text
.
├── README.md
├── LICENSE
├── config/
│   └── firewall-allow.list              # 出站 IPv4/CIDR 白名单（默认空 = 默认拒绝）
├── docker/
│   ├── Dockerfile                       # hexstrike-kali:v6 基础镜像
│   └── Dockerfile.full.example          # 派生 v6-full 的 Metasploit/Ghidra 示例
├── dsh-adapt/
│   ├── README.md                        # dsh-purge redteam 接入说明
│   ├── apply_redteam_remote.mjs         # 追加角色提示词 + 安装 instabox-remote-kali 技能
│   └── redteam-persona-remote.md        # redteam 预设 persona 补丁文本
├── dsh-plugin/
│   └── hexstrike-mcp/
│       ├── package.json                 # @local/hexstrike-mcp bundle
│       ├── cordis.patch.yml             # 插入 dsh-mcp-client 的 stdio 桥接
│       └── README.md
├── scripts/
│   ├── bootstrap.sh                     # 幂等初始部署（目录/脚本/systemd/镜像/容器/防火墙）
│   ├── smoke-test.sh                    # 部署后冒烟检查
│   ├── allow-target.sh                  # add/remove/list 白名单并重载防火墙
│   ├── install-remote-tools.sh          # 下载 fscan/gogo/suo5/frp/chisel 到持久卷
│   ├── firewall-apply.sh                # 应用 DOCKER-USER + INPUT 规则
│   └── run-hexstrike.sh                 # 重建/启动容器（支持 IMAGE 环境变量）
└── systemd/
    └── hexstrike-egress-firewall.service
```

## 前置条件

- 已安装并登录 Instabox CLI（`npx instabox@latest`，`instabox whoami` 有输出）。
- 一台运行中的 Linux 沙箱，默认名称 `work`（`instabox create --name work --template agent-browser`）；模板自带 Docker 与免密 `sudo`。
- 若使用 DSH 桥接：DSH 已安装并能访问其 `plugin-studio` RPC 或插件管理页；本机可执行 `instabox` CLI（用于 `instabox ssh`）。
- 若使用侧边栏云电脑插件：DSH 0.2.1-rc.5 对应 `@forever-lwy/dsh-instabox@0.2.1`（release 提交 `5a3ac54`）；更新版本的 DSH 使用对应 release 即可。

## 部署

以下命令默认在 Instabox 沙箱 `work` 内执行；先把仓库文件放到虚拟机（例如 `instabox push work ./instabox-hexstrike /data/src/instabox-hexstrike`），然后进入仓库目录：

```bash
cd /data/src/instabox-hexstrike
```

完成第 2 步的磁盘迁移后，可以直接用一键脚本完成第 1、3、4、5 步（幂等）：

```bash
sudo bash scripts/bootstrap.sh
sudo bash scripts/smoke-test.sh
```

随后跳到第 6 步接入 DSH。下面保留逐步命令，便于审阅与手工排错。

### 1. 准备持久目录与脚本

```bash
sudo mkdir -p /data/hexstrike /data/hexstrike/work \
  /data/hexstrike-tools/bin /data/hexstrike-tools/wordlists /data/hexstrike-tools/seclists
sudo install -m 644 docker/Dockerfile /data/hexstrike/Dockerfile
sudo install -m 755 scripts/run-hexstrike.sh /data/hexstrike/run-hexstrike.sh
sudo install -m 755 scripts/firewall-apply.sh /data/hexstrike/firewall-apply.sh
sudo install -m 755 scripts/allow-target.sh /data/hexstrike/allow-target.sh
sudo install -m 755 scripts/install-remote-tools.sh /data/hexstrike/install-remote-tools.sh
sudo install -m 644 config/firewall-allow.list /data/hexstrike/firewall-allow.list
sudo install -m 644 systemd/hexstrike-egress-firewall.service /etc/systemd/system/
sudo systemctl daemon-reload
```

### 2. 把 Docker 与 containerd 根目录迁到 `/data`（强烈建议）

Docker 29 在 Kali 上默认使用 `overlayfs` 驱动，镜像快照实际存放在 containerd 根目录；只迁 `/var/lib/docker` 释放不了主要空间，两个都要迁。

```bash
sudo docker stop -t 10 hexstrike 2>/dev/null || true
sudo systemctl stop docker.socket docker.service containerd.service
sudo mkdir -p /data/docker /data/containerd
sudo cp -a /var/lib/docker/. /data/docker/
sudo cp -a /var/lib/containerd/. /data/containerd/
printf '{\n  "data-root": "/data/docker"\n}\n' | sudo tee /etc/docker/daemon.json
printf '\nroot = "/data/containerd"\n' | sudo tee -a /etc/containerd/config.toml
sudo systemctl start containerd.service docker.socket docker.service
sudo docker info --format 'driver={{.Driver}} root={{.DockerRootDir}}'
sudo containerd config dump | grep -E '^root =|^state ='
```

确认 `root=/data/docker` 且 containerd 的 `root` 为 `/data/containerd` 后，再清理旧目录释放根盘空间：

```bash
sudo rm -rf /var/lib/docker /var/lib/containerd
```

### 3. 构建基础镜像

```bash
cd /data/hexstrike
sudo docker build -t hexstrike-kali:v6 .
```

镜像包含 `hexstrike-ai` 与 29 个常用工具（nmap、masscan、rustscan、sqlmap、ffuf、gobuster、feroxbuster、dirsearch、nikto、wpscan、nuclei、subfinder、amass、theharvester、wafw00f、dalfox、hydra、john、hashcat、netexec、smbmap、enum4linux-ng、responder 等）。

### 4. 启动 HexStrike 容器

```bash
bash /data/hexstrike/run-hexstrike.sh
# 自定义镜像（派生镜像扩展后）：
# IMAGE=hexstrike-kali:v6-full bash /data/hexstrike/run-hexstrike.sh
```

脚本会创建 `hexnet` 网络（`172.30.250.0/24`），并以固定 IP `172.30.250.2` 启动容器 `hexstrike`；容器内 `hexstrike_server` 监听 `127.0.0.1:8888`，不对宿主机或公网发布端口。

验证服务：

```bash
sudo docker exec hexstrike curl -fsS http://127.0.0.1:8888/health
sudo docker ps --filter name=hexstrike
```

### 5. 启用防火墙护栏

编辑 `/data/hexstrike/firewall-allow.list` 写入授权目标 IPv4/CIDR（每行一个，默认全部拒绝），然后：

```bash
sudo systemctl enable --now hexstrike-egress-firewall.service
# 修改白名单后重载：
sudo systemctl restart hexstrike-egress-firewall.service
```

检查规则并运行冒烟测试：

```bash
sudo iptables -S DOCKER-USER
sudo iptables -S HEXSTRIKE-EGRESS
sudo iptables -S INPUT | head -5
sudo iptables -S HEXSTRIKE-HOST-GUARD
sudo bash scripts/smoke-test.sh
```

`smoke-test.sh` 会检查容器运行、HexStrike health、systemd 单元、两层防火墙规则、容器到宿主网关阻断，以及空白名单时的外联默认拒绝。

### 6. 接入 DeepSeek Harness（DSH）MCP

1. 把 `dsh-plugin/hexstrike-mcp/` 复制到本机（例如 `C:\Users\<USER>\Desktop\hexstrike-mcp`）。
2. 编辑 `cordis.patch.yml` 中的 `command`，改为本机 `instabox.exe` 的绝对路径（默认 `C:\Users\<USER>\AppData\Local\Programs\instabox\instabox.exe`）。
3. 通过 DSH 插件管理或 plugin-studio RPC 安装本地 bundle：

```text
POST http://<dsh-host>:3080/plugin-studio/rpc?method=installBundle&args=["C:\\Users\\<USER>\\Desktop\\hexstrike-mcp",{"enabled":true}]
```

安装成功后，模型工具中出现 `mcp__hexstrike__*`（150 个）。验证：

```text
mcp__hexstrike__display_system_metrics()
mcp__hexstrike__nmap_scan(target="127.0.0.1", scan_type="-sV", ports="8888")
```

> 说明：容器重建会断开现有 stdio MCP 子进程，`dsh-mcp-client` 会在约 30 秒内自动重连，无需重启 DSH。
>
> 如果还需要 DSH 侧边栏的 Instabox 云电脑面板，可另装 `@forever-lwy/dsh-instabox`；其 API Key 存 DSH 凭据 `INSTABOX_API_KEY`，不要写入仓库或配置文件。

### 7. 红队模式接入（dsh-purge 演练台）

不改 dsh-purge 源码，复用它的资产库、证据、计分与报告；执行层切换到 Instabox + HexStrike：

1. 备份并修改 redteam 预设在 `$DSH_HOME/.agent-presets/redteam/agent.cordis.yml` 的 `persona.config.prefix`，加入 `dsh-adapt/redteam-persona-remote.md` 里的两段（环境固定为远程、preflight 仅作参考）。重启 DSH 或重载预设后对新红队会话生效。
2. 追加现有靶标的角色提示词并安装技能 `instabox-remote-kali`（幂等，可重复执行）：

```bash
DSH_HOME="$DSH_HOME" node dsh-adapt/apply_redteam_remote.mjs
```

3. 在演练台开靶后，扫描前先放行该靶标授权的 IPv4/CIDR（也可在红队会话中由指挥官执行）：

```bash
instabox exec work -- sudo /data/hexstrike/allow-target.sh add 10.10.10.0/24
instabox exec work -- sudo /data/hexstrike/allow-target.sh list
```

4. 子智能体默认优先调用 `mcp__hexstrike__*`，自定义命令走 `instabox exec work -- docker exec hexstrike ...`，远程工具在 `/opt/tools/bin/`；结果仍通过 `redteam_asset_*` / `redteam_vuln_*` / `redteam_evidence_*` / `redteam_score_*` 落库。详见 `dsh-adapt/README.md`。

## 出站白名单与宿主隔离

- `firewall-allow.list` **只接受 IPv4 地址/CIDR**；写域名会被校验拒绝。iptables 只处理 IP，域名级控制需要额外 HTTP 代理。
- 白名单条目会同时放行 TCP/UDP 等所有协议的目标 IP；只填你授权的目标网段。
- 空文件 = 默认拒绝所有容器转发外联；此时本地 `127.0.0.1:8888` 健康和 `docker exec` 仍然正常。
- 容器访问宿主机网关（`172.30.250.1`）、宿主 eth0 或其他宿主本地服务时走 `INPUT`，由 `HEXSTRIKE-HOST-GUARD` 拦截。宿主发起的连接不受影响。
- 容器 DNS 通过 Docker 内置解析器（`127.0.0.11`）工作，不依赖上述两条链。
- 修改 `/data/hexstrike/firewall-allow.list` 后必须 `sudo systemctl restart hexstrike-egress-firewall.service` 才会生效；非法条目会让脚本报错退出并保留旧规则。推荐使用 helper（会校验、去重并自动重载）：

```bash
sudo /data/hexstrike/allow-target.sh add 10.10.10.0/24
sudo /data/hexstrike/allow-target.sh list
sudo /data/hexstrike/allow-target.sh remove 10.10.10.0/24
```

自测方法（不修改最终配置）：

```bash
# 空名单：外联应超时
sudo docker exec hexstrike curl -sS --max-time 4 -o /dev/null -w '%{http_code}\n' http://1.1.1.1 || true
# 临时加入 1.1.1.1/32 并重载后应返回 301/200，同时宿主网关仍不可达
```

## 镜像扩展与持久化

### 派生镜像（推荐）

保持 `hexstrike-kali:v6` 干净，按需构建扩展 tag：

```bash
cat > /data/hexstrike/Dockerfile.full <<'EOF'
FROM hexstrike-kali:v6
RUN apt-get update && apt-get install -y --no-install-recommends \
    metasploit-framework ghidra \
 && apt-get clean && rm -rf /var/lib/apt/lists/*
EOF
cd /data/hexstrike
sudo docker build -f Dockerfile.full -t hexstrike-kali:v6-full .
IMAGE=hexstrike-kali:v6-full bash /data/hexstrike/run-hexstrike.sh
```

回退到基础镜像：

```bash
IMAGE=hexstrike-kali:v6 bash /data/hexstrike/run-hexstrike.sh
```

- 不要用 `docker commit`：它不可复现，会持续膨胀可写层。
- 新增 `FROM hexstrike-kali:v6` 子镜像或追加新 `RUN` 层可以复用已有基础层；直接改已有 `RUN apt-get install` 行会使该层缓存失效。
- 基础层与构建缓存位于 `/data/docker`（Docker 29 overlayfs 驱动的快照位于 `/data/containerd`）。

### 大型字典与静态工具

- 放到宿主机 `/data/hexstrike-tools/seclists/`、`/data/hexstrike-tools/wordlists/`、`/data/hexstrike-tools/bin/`。
- 容器内对应路径为 `/opt/tools/...`；调用 HexStrike 工具时把 `wordlist` 参数指向 `/opt/tools/seclists/...`。
- 静态二进制文件直接放入 `/data/hexstrike-tools/bin/` 即可在容器内 `/opt/tools/bin/<name>` 调用，无需重建镜像。
- 红队技能常用的远程工具可一键安装（fscan 2.2.4、gogo 2.15.0、suo5 2.2.0、frp 0.72.1、chisel 1.13.1，Linux x86_64）：

```bash
sudo /data/hexstrike/install-remote-tools.sh
```

- SecLists 可用稀疏克隆节省空间：

```bash
git clone --depth 1 --filter=blob:none --sparse https://github.com/danielmiessler/SecLists.git /data/hexstrike-tools/seclists
git -C /data/hexstrike-tools/seclists sparse-checkout set Discovery/Web-Content Discovery/DNS Passwords Usernames Fuzzing
```

## 运维命令

```bash
# 查看容器与日志
sudo docker ps --filter name=hexstrike
sudo docker logs --tail 100 hexstrike

# 健康检查
sudo docker exec hexstrike curl -fsS http://127.0.0.1:8888/health

# 重建容器（不重建镜像）
bash /data/hexstrike/run-hexstrike.sh

# 查看防火墙计数 / 规则
sudo iptables -L HEXSTRIKE-EGRESS -n -v
sudo iptables -L HEXSTRIKE-HOST-GUARD -n -v
sudo systemctl status hexstrike-egress-firewall.service

# 冒烟测试
sudo bash scripts/smoke-test.sh
```

## 红队基础设施节点（Arsenal）

已把 `45.32.52.156`（qingyun）改造成独立基础设施节点，补齐 C2 / 隧道 / 横向短板：

- frps（7000）+ chisel（8443）+ Sliver C2 mTLS/HTTPS（8888/443）+ Ligolo-ng proxy（11601）
- 沙箱出站白名单已加入 `45.32.52.156/32`，容器内实测全部端口可达
- 部署明细、凭证位置与客户端示例见 [`infra/qingyun-arsenal.md`](infra/qingyun-arsenal.md)

## 已知限制

- 沙箱没有 `/dev/kvm`，HexStrike 以容器方式运行；不要在沙箱内再套完整 Kali 虚拟机。
- 云端 VM 没有 Wi-Fi、蓝牙、RFID、USB 物理接口，相关硬件工具在容器内不可用。
- 免费 Instabox 实例默认空闲 30 分钟自动暂停、单次运行上限 120 分钟；长任务请拆分或保持活动。
- 容器无公网端口：HexStrike REST API 仅绑定容器内 `127.0.0.1:8888`，MCP 通过 SSH stdio 进入；需要调试 REST 时用 `docker exec` 或端口转发自行评估暴露面。
- 防火墙按 IPv4/CIDR 管理，不支持域名级白名单；容器网络也未启用 IPv6。
- 基础镜像 `hexstrike-kali:v6` 安装 29/127 个 HexStrike 识别到的工具（核心工具 8/8 可用）；派生镜像 `v6-full`（增加 Metasploit、Ghidra）为 32/127，其余工具按需通过派生镜像添加。
- DSH 0.2.1-rc.5 的 Instabox 侧边栏插件需要 `@forever-lwy/dsh-instabox@0.2.1`；升级 DSH 后再使用对应版本。
- dsh-purge 的 `redteam_preflight` 检查宿主机环境；远程模式下仅作参考，角色提示词已改写为优先使用 HexStrike/远程工具。FOFA_KEY、VPS 仍需真实配置才能使用对应能力；冰蝎/哥斯拉等 GUI 工具需在 Instabox 桌面或宿主机转发后使用。
- redteam 预设 persona 的远程补丁位于 `$DSH_HOME/.agent-presets/redteam/agent.cordis.yml`（dsh-purge 会保留用户修改，但大版本重装后建议重新核对）；当前环境备份在 `$DSH_HOME/redteam/backups/`。

## 参考

- [HexStrike AI 源码](https://github.com/0x4m4/hexstrike-ai)
- [Kali `hexstrike-ai` 包](https://www.kali.org/tools/hexstrike-ai/)
- [Instabox](https://instabox.sh/) 与 `instabox` CLI
- [dsh-instabox 插件](https://github.com/forever-lwy/dsh-instabox)
- [dsh-purge 演练台](https://github.com/chouorange6/unrestricted)
