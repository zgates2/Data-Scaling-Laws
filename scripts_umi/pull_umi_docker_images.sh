#!/usr/bin/env bash
# 拉取 UMI SLAM 管道所需的 Docker 镜像（安装 Docker 后执行）

set -e
echo "==> 拉取 chicheng/openicc:latest（步骤 01 提取 GoPro IMU）"
docker pull chicheng/openicc:latest
echo "==> 拉取 chicheng/orb_slam3:latest（步骤 02/03 建图与 SLAM 定位）"
docker pull chicheng/orb_slam3:latest
echo "==> 完成。可继续运行: python run_slam_pipeline.py <session_dir>"
