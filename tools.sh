#!/usr/bin/env bash
# tools.sh — 容器内自定义工具管理快捷脚本
# 用法：
#   ./tools.sh bootstrap-pip         首次：为镜像补装 pip（官方镜像不含 pip），装进持久化层
#   ./tools.sh install <pip-package> 安装 Python 包（--user，持久化）
#   ./tools.sh list                  列出已安装的 pip 包（用户级）
#   ./tools.sh shell                 进入容器 shell
#   ./tools.sh exec <cmd>            在容器内执行命令

set -euo pipefail

CMD="${1:-help}"

# 判断容器内 pip 是否可用
pip_available() {
  docker compose exec -T openclaw-gateway sh -c \
    'command -v pip >/dev/null 2>&1 || python3 -m pip --version >/dev/null 2>&1'
}

case "${CMD}" in
  bootstrap-pip)
    echo "🐍 用 get-pip.py 把 pip 装进持久化层（~/.local）..."
    docker compose exec -T openclaw-gateway sh -c \
      'curl -fsSL https://bootstrap.pypa.io/get-pip.py -o /tmp/get-pip.py && python3 /tmp/get-pip.py --user --break-system-packages && rm /tmp/get-pip.py'
    echo "✅ pip 已安装到 ~/.local/bin/pip（持久化）"
    ;;
  install)
    shift
    if ! pip_available; then
      echo "❌ 容器内未找到 pip（官方镜像默认不含）。先运行: ./tools.sh bootstrap-pip" >&2
      exit 1
    fi
    echo "📦 安装到持久化层: $*"
    docker compose exec openclaw-gateway pip install --user --break-system-packages "$@"
    ;;
  list)
    echo "📋 用户级 Python 包:"
    docker compose exec openclaw-gateway pip list --user 2>/dev/null || \
      docker compose exec openclaw-gateway python3 -m pip list --user 2>/dev/null || \
      echo "（pip 未安装，运行 ./tools.sh bootstrap-pip）"
    ;;
  shell)
    echo "🐚 进入容器 shell..."
    docker compose exec openclaw-gateway bash
    ;;
  exec)
    shift
    docker compose exec openclaw-gateway "$@"
    ;;
  *)
    cat <<'USAGE'
用法:
  ./tools.sh bootstrap-pip         首次补装 pip 到持久化层（官方镜像不含 pip）
  ./tools.sh install <package>     安装 Python 包（--user，持久化）
  ./tools.sh list                  列出已安装的用户级 pip 包
  ./tools.sh shell                 进入容器 shell
  ./tools.sh exec <cmd>            在容器内执行命令
USAGE
    ;;
esac
