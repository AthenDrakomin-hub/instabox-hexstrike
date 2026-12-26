# dsh-purge 演练台适配

本目录把 Instabox `work` 沙箱（HexStrike AI MCP v6.0）接入 dsh-purge 的红队演练台：

- `redteam-persona-remote.md`：redteam 预设 persona 的远程执行补丁（手工合入 `$DSH_HOME/.agent-presets/redteam/agent.cordis.yml`，重启 DSH 后对指挥官生效）。
- `apply_redteam_remote.mjs`：给所有现有靶标的 `engagements/<id>/agents/{plan,recon,assess,vuln-scan,exploit,internal}.md` 追加远程执行块（幂等），并写入技能 `$DSH_HOME/skills/instabox-remote-kali/SKILL.md`。

```bash
# 先备份预设
cp "$DSH_HOME/.agent-presets/redteam/agent.cordis.yml" \
   "$DSH_HOME/.agent-presets/redteam/agent.cordis.yml.bak"

# 追加角色提示词与技能（不修改 dsh-purge 包源码）
DSH_HOME="$DSH_HOME" node apply_redteam_remote.mjs

# 重启 DSH 后新建/重开红队会话；子智能体角色稿即时生效
```

使用约束：

- 靶标新增前先放行 IPv4/CIDR：`instabox exec work -- sudo /data/hexstrike/allow-target.sh add <CIDR>`。
- 演练台自带技能中的 Windows 路径需按 persona 规则替换为 `/opt/tools/bin/...` 与 `/work/...`；`redteam_preflight` 宿主机提示仅作参考。
- dsh-purge 升级可能更新默认角色提示词；重新运行本脚本只会补缺失的标记块，不会重复追加。
