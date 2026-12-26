#!/usr/bin/env node
// Idempotently adapt DSH-purge redteam role prompts and add the remote-Kali skill.
// Usage: node apply_redteam_remote.mjs [--dsh-home <path>]
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, resolve } from 'node:path';

const MARKER = '<!-- instabox-remote-exec v1 -->';
const ROLES = ['plan', 'recon', 'assess', 'vuln-scan', 'exploit', 'internal'];

const argHome = process.argv.indexOf('--dsh-home');
const dshHome = resolve(argHome >= 0 ? process.argv[argHome + 1] : (process.env.DSH_HOME || join(homedir(), '.dsh')));
const redteamRoot = join(dshHome, 'redteam');
const engagementsRoot = join(redteamRoot, 'engagements');

const BLOCK = `${MARKER}
## 远程执行环境：Instabox + HexStrike（硬约束，优先于上文 Windows 本机路径）
- 本机 Windows 只负责指挥、资产库、调度与报告；所有扫描、探测、爆破、利用、内网命令都在 Instabox 沙箱 \`work\` 的 \`hexstrike\` 容器（Kali Rolling，镜像 \`hexstrike-kali:v6-full\`）中执行。
- 首选工具：全局 MCP 工具 \`mcp__hexstrike__*\`（150 个，运行在 Instabox \`work\`）。侦察、扫描、Web、漏洞、密码、二进制、云等任务优先调用对应 \`mcp__hexstrike__*\` 工具。
- 原生命令：在 \`pwsh\` 中调用 \`instabox exec work -- <命令>\`（长任务用 \`instabox exec --background work -- ...\` 或 \`docker exec -d\`）；容器内命令：\`instabox exec work -- docker exec hexstrike <命令>\`。容器 \`/work\` 对应宿主机 \`/data/hexstrike/work\`；取回产物：\`instabox pull work /data/hexstrike/work/<file> <本地路径>\`。
- 持久工具在容器 \`/opt/tools/bin/\`：\`fscan\`、\`gogo\`、\`suo5\`、\`frpc\`、\`frps\`、\`chisel\`；容器内另有 nmap、nuclei、sqlmap、ffuf、gobuster、feroxbuster、netexec、smbmap、enum4linux-ng、responder、metasploit、ghidra 等。技能正文里的 \`C:\\Users\\...\\tools\\win\\*.exe\`、\`D:\\redteam\\...\` 一律替换为远程 Linux 路径，忽略 Windows Defender 相关说明。
- 出站白名单是硬性前置：先检查/放行授权 IPv4 或 CIDR：
  \`instabox exec work -- sudo /data/hexstrike/allow-target.sh list\`
  \`instabox exec work -- sudo /data/hexstrike/allow-target.sh add <IPv4|CIDR>\`
  只放行本靶标授权范围内的目标；域名先解析成 IP/CIDR。未放行会表现为连接超时。
- \`redteam_preflight\` 检查的是宿主机 Windows 环境，结果仅作参考：缺 FOFA_KEY、VPS、gogo、fscan 等不阻塞开工；能用 \`mcp__hexstrike__*\` 或远程 \`/opt/tools/bin\` 覆盖的直接做；确实无替代能力时按降级方案处理并在报告中说明。
- 浏览器实测（凭据登录、WebShell/隧道验证）优先用 Instabox 桌面 Chromium，或通过 \`instabox port-forward\`/SSH 转发到宿主机；命令与原始证据仍按原流程通过 \`redteam_*\` 工具落库。
`;

const SKILL = `---
name: instabox-remote-kali
description: Use in redteam mode when running scans or exploit steps on the Instabox work sandbox via HexStrike MCP or remote shell instead of local Windows tools.
---

# Instabox 远程 Kali 执行

红队模式下，实际扫描与利用在 Instabox 沙箱 \`work\` 的 \`hexstrike\` 容器（Kali Rolling，\`hexstrike-kali:v6-full\`）中执行；本机 Windows 只做指挥、资产库与报告。

## 首选：HexStrike MCP

150 个 \`mcp__hexstrike__*\` 工具已在 DSH 全局注册，例如：

- 侦察/端口：\`mcp__hexstrike__nmap_scan\`、\`mcp__hexstrike__masscan_scan\`、\`mcp__hexstrike__subfinder_scan\`
- Web：\`mcp__hexstrike__whatweb_scan\`、\`mcp__hexstrike__ffuf_scan\`、\`mcp__hexstrike__nuclei_scan\`、\`mcp__hexstrike__sqlmap_scan\`
- 其它：\`mcp__hexstrike__netexec_scan\`、\`mcp__hexstrike__hydra_attack\`、\`mcp__hexstrike__metasploit_run\`
- 需要按当前可用工具选择时，先调用 \`mcp__hexstrike__select_optimal_tools_ai\` 或看 \`mcp__hexstrike__display_system_metrics\`

## 出站白名单（必须先做）

\`\`\`powershell
instabox exec work -- sudo /data/hexstrike/allow-target.sh list
instabox exec work -- sudo /data/hexstrike/allow-target.sh add 10.10.10.0/24
\`\`\`

只需添加当前靶标授权范围；域名解析为 IP/CIDR 后再放行。移除用 \`remove <CIDR>\`。

## 远程 shell 与文件

\`\`\`powershell
instabox exec work -- docker exec hexstrike <command>
instabox exec --background work -- docker exec hexstrike <long-running-command>
instabox pull work /data/hexstrike/work/<file> .\\<file>
\`\`\`

容器内路径：\`/work\`（宿主机 \`/data/hexstrike/work\`）、\`/opt/tools\`（宿主机 \`/data/hexstrike-tools\`）。

## 远程工具

容器 \`/opt/tools/bin/\` 下提供：\`fscan\`、\`gogo\`、\`suo5\`、\`frpc\`、\`frps\`、\`chisel\`；另可用镜像内 nmap、nuclei、sqlmap、ffuf、gobuster、feroxbuster、netexec、smbmap、enum4linux-ng、responder、metasploit、ghidra。

\`\`\`powershell
instabox exec work -- docker exec hexstrike /opt/tools/bin/fscan -h 10.10.10.0/24
instabox exec work -- docker exec hexstrike /opt/tools/bin/gogo -i 10.10.10.0/24
# 隧道用后台/分离方式启动，日志写到 /work
instabox exec work -- docker exec -d hexstrike /opt/tools/bin/suo5 -t http://TARGET/shell.jsp -l 127.0.0.1:1080
\`\`\`

技能正文中的 Windows 路径（\`C:\\Users\\...\\tools\\win\\*.exe\`、\`D:\\redteam\\...\`）按远程路径替换；Windows Defender 提示不适用于远程 Kali。

## 预检与落库

- \`redteam_preflight\` 只反映宿主机 Windows；缺 FOFA_KEY/VPS/本机工具时，先用 HexStrike MCP 或远程 \`/opt/tools/bin\` 覆盖；无替代能力时降级并如实记录。
- 每条资产/漏洞/证据仍用 \`redteam_asset_*\`、\`redteam_vuln_*\`、\`redteam_evidence_*\`、\`redteam_score_*\` 落库，并在命令/结果字段保留实际远程命令。
`;

function writeSkill() {
  const dir = join(dshHome, 'skills', 'instabox-remote-kali');
  mkdirSync(dir, { recursive: true });
  writeFileSync(join(dir, 'SKILL.md'), SKILL, 'utf8');
  return join(dir, 'SKILL.md');
}

function applyPrompts() {
  if (!existsSync(engagementsRoot)) return { changed: [], skipped: [], missing: true };
  const changed = [];
  const skipped = [];
  for (const name of readdirSync(engagementsRoot)) {
    const dir = join(engagementsRoot, name, 'agents');
    if (!existsSync(dir)) continue;
    for (const role of ROLES) {
      const file = join(dir, `${role}.md`);
      if (!existsSync(file)) continue;
      const text = readFileSync(file, 'utf8');
      if (text.includes(MARKER)) {
        skipped.push(file);
        continue;
      }
      const sep = text.endsWith('\n') ? '\n' : '\n\n';
      writeFileSync(file, text + sep + BLOCK + '\n', 'utf8');
      changed.push(file);
    }
  }
  return { changed, skipped };
}

const skillPath = writeSkill();
const result = applyPrompts();
console.log(JSON.stringify({
  dshHome,
  skillPath,
  promptsChanged: result.changed.length,
  promptsSkipped: result.skipped.length,
  engagementsMissing: Boolean(result.missing),
}, null, 2));
