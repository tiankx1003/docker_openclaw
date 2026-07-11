# Docker OpenClaw 🦞

容器化部署 [OpenClaw](https://github.com/openclaw/openclaw) Gateway，支持版本热更新与自定义工具持久化。

## 设计思路

将 **OpenClaw 本体**（随版本更新）与 **自定义环境工具**（长期保留）解耦：

```
┌───────────────────────────────────┐
│          Docker Container          │
│  ┌─────────────────────────────┐  │
│  │  ghcr.io/openclaw/openclaw  │  │  ← 随版本更新（重建即更新）
│  │  OpenClaw 本体（无状态）     │  │
│  └─────────────────────────────┘  │
│            ↕ mount                 │
│  ┌────────────┐ ┌──────────────┐  │
│  │ bind mount │ │ named volume │  │
│  │ 配置/工作区 │ │ 自定义工具层 │  │  ← 重启不丢失
│  │ (宿主机目录)│ │ (.local/bin) │  │
│  └────────────┘ └──────────────┘  │
└───────────────────────────────────┘
```

| 层 | 存储方式 | 更新时是否保留 |
|---|---|---|
| OpenClaw 本体 | 容器镜像 | ❌ 随镜像更新 |
| Gateway 配置 (`openclaw.json`) | 宿主机 bind mount | ✅ |
| Agent 工作区 | 宿主机 bind mount | ✅ |
| Auth profiles / 密钥 | 宿主机 bind mount | ✅ |
| Python 包 / Node 工具 / CLI | Named volume | ✅ |

## 前置条件

- Docker Engine 24+ 或 Docker Desktop
- Docker Compose v2
- 至少 2GB 可用内存

## 快速开始

```bash
# 1. 克隆本仓库
git clone <your-repo-url> docker-openclaw
cd docker-openclaw

# 2.（可选）创建 .env 自定义配置
cp .env.example .env
# 编辑 .env 设置镜像版本、宿主机端口等

# 3. 准备持久化目录
#    容器以 uid 1000 (node) 运行。Linux 下 bind 目录需匹配属主；
#    macOS Docker Desktop 不强制 uid 匹配，可跳过 chown。
mkdir -p openclaw-config openclaw-workspace openclaw-secrets
sudo chown -R 1000:1000 openclaw-config openclaw-workspace openclaw-secrets 2>/dev/null || true

# 4. 首次配置（生成 openclaw.json 到持久化目录）
#    交互式完整 onboarding（填模型 / 认证 / 渠道）：
docker compose run --rm openclaw-gateway node openclaw.mjs setup --wizard
#    或非交互本地基线（快速起一个 local 模式 gateway）：
# docker compose run --rm openclaw-gateway node openclaw.mjs setup --non-interactive --accept-risk --mode local

# 5. 启动 gateway
docker compose up -d

# 6. 查看日志，等待启动完成
docker compose logs -f openclaw-gateway
# 看到 [gateway] ready 即为成功

# 7. 首次使用自定义工具前，修正持久化层属主（一次性）
docker compose exec -u root openclaw-gateway chown -R 1000:1000 /home/node/.local

# 8. 打开控制面板（浏览器）
open http://127.0.0.1:18800/
```

> **说明**
> - 第 4 步之前直接 `up -d` 会因缺少配置而 restart 循环（日志提示 `Missing config. Run openclaw setup`），属正常现象，完成 setup 后即可正常启动。
> - `docker-compose.yml` 已通过 `command` 默认 `--bind lan`：gateway 监听容器网卡，宿主机经端口映射 `18800 → 18789` 可达控制面板（镜像默认的 `loopback` 仅容器内可达）。
> - Gateway 默认 token 认证，token 存于 `openclaw-config/openclaw.json` 的 `gateway.auth.token`；浏览器首次访问控制面板时按页面提示填入，或运行 `docker compose exec openclaw-gateway node openclaw.mjs dashboard` 自动带 token 打开。

## 目录结构

```
docker_openclaw/
├── docker-compose.yml    # 主编排文件
├── .env.example          # 环境变量模板
├── .gitignore
├── update.sh             # 一键更新脚本
├── tools.sh              # 工具管理快捷脚本
├── README.md
│
│   ── 以下由 Docker 自动创建 ──
├── openclaw-config/      # OpenClaw 配置（openclaw.json, .env 等）
├── openclaw-workspace/   # Agent 工作区
└── openclaw-secrets/     # 认证密钥
```

## 日常操作

### 更新 OpenClaw 版本

```bash
# 更新到最新版
./update.sh

# 更新到指定版本
./update.sh 2026.7.1

# 或手动操作
docker compose pull
docker compose up -d
```

> 更新只重建容器，配置、工作区和自定义工具全部保留。

### 安装自定义工具

所有自定义工具安装到 `/home/node/.local`（持久化 named volume），重启不丢失。

> ⚠️ 官方镜像**不含 pip**（也无 ensurepip）。安装 Python 包前需先 `./tools.sh bootstrap-pip` 补装一次（装进持久化层）；Node 工具开箱即用。首次使用前还需确保 `~/.local` 属主为 node（见快速开始第 7 步）。

```bash
# 首次：补装 pip 到持久化层（一次性，get-pip.py --user）
./tools.sh bootstrap-pip

# Python 包（pip --user，持久化）
./tools.sh install requests pandas scikit-learn

# Node 全局工具（NPM_CONFIG_PREFIX 已指向 ~/.local，自动持久化）
./tools.sh exec npm install -g typescript prettier

# 或直接进入容器操作
./tools.sh shell
# 容器内：
pip install --user your-package
npm install -g your-package
# 二进制工具：
curl -L https://example.com/tool -o ~/.local/bin/tool && chmod +x ~/.local/bin/tool

# 查看已安装的 pip 包
./tools.sh list
```

> `PATH` 已包含 `/home/node/.local/bin`，pip / npm 安装的工具可直接使用。

### 访问宿主机服务

容器内通过 `host.docker.internal` 访问宿主机服务：

| 服务 | 容器内地址 |
|---|---|
| Ollama | `http://host.docker.internal:11434` |
| LM Studio | `http://host.docker.internal:1234` |
| 本地代理 | `http://host.docker.internal:7890` |

宿主机服务需绑定到 `0.0.0.0` 才能被容器访问。

### 健康检查

```bash
# 容器自带 healthcheck，也可手动检查
curl -fsS http://127.0.0.1:18800/healthz   # 存活
curl -fsS http://127.0.0.1:18800/readyz     # 就绪
```

## 备份

需要备份的目录：

```bash
# 关键数据
tar czf openclaw-backup-$(date +%Y%m%d).tar.gz \
  openclaw-config/ \
  openclaw-workspace/ \
  openclaw-secrets/

# 自定义工具 volume（可选）
# volume 名 = "<项目名>_tools-home"，项目名默认是当前目录名小写，可被 COMPOSE_PROJECT_NAME 覆盖
# 下面用 grep 自动匹配实际名字，无需关心前缀
docker run --rm \
  -v "$(docker volume ls -q | grep 'tools-home$'):/data" \
  -v "$(pwd):/backup" \
  alpine tar czf /backup/tools-home-backup.tar.gz -C /data .
```

## 开启 Sandbox（可选）

如需 agent 工具沙箱隔离，取消 `docker-compose.yml` 中的注释：

```yaml
volumes:
  - /var/run/docker.sock:/var/run/docker.sock
```

并在容器内配置：

```bash
docker compose exec openclaw-gateway node openclaw.mjs config set \
  agents.defaults.sandbox.mode non-main
```

> ⚠️ **安全提示**：挂载 `docker.sock` 等同于赋予容器宿主机的 root 权限（可任意启停容器、挂载文件系统）。仅在可信环境、且信任 OpenClaw 内所有 agent 代码时启用。

## 常见问题

### 权限错误 (EACCES)

容器以 uid 1000 (`node` 用户) 运行，宿主机 bind mount 目录需匹配属主：

```bash
sudo chown -R 1000:1000 openclaw-config openclaw-workspace openclaw-secrets
```

`tools-home` named volume 首次创建时，若镜像内 `~/.local` 不存在，volume 可能被挂成 root 属主，导致 `pip install --user` 写入失败。验证：

```bash
./tools.sh exec ls -ld /home/node/.local   # 属主应为 node(1000)
```

若不是，用 root 身份修复：

```bash
docker compose exec -u root chown -R 1000:1000 /home/node/.local
```

### 容器内 pip 安装的包找不到

先确认 pip 已安装（官方镜像默认不含，需 `./tools.sh bootstrap-pip`），且包安装在用户目录：
```bash
pip install --user <package>          # ✅ 持久化
pip install <package>                 # ❌ 重启丢失
```

### 构建时 OOM (exit 137)

如使用自定义镜像构建，确保宿主机至少 2GB 可用内存。

## 参考

- [OpenClaw 官方文档](https://docs.openclaw.ai)
- [OpenClaw GitHub](https://github.com/openclaw/openclaw)
- [Docker 部署文档](https://docs.openclaw.ai/install/docker)

---

_基于 OpenClaw 官方 Docker 镜像，添加持久化工具层以适配频繁更新场景。_
