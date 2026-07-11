#!/usr/bin/env bash
# update.sh — 一键更新 OpenClaw 到指定版本
# 用法：./update.sh [image-tag]
# 示例：./update.sh            # 更新到 latest
#       ./update.sh 2026.7.1   # 更新到指定版本

set -euo pipefail

IMAGE_TAG="${1:-latest}"
export OPENCLAW_IMAGE="ghcr.io/openclaw/openclaw:${IMAGE_TAG}"

echo "🔄 拉取镜像: ${OPENCLAW_IMAGE}"
docker compose pull

echo "⏳ 重建容器（配置和工具全部保留）..."
docker compose up -d

echo "✅ 完成！当前运行镜像: ${OPENCLAW_IMAGE}"
docker compose ps
