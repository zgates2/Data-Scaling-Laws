#!/usr/bin/env bash
# 在 Ubuntu 上安装 Docker，供 UMI SLAM 管道（01 提取 IMU、02/03 ORB-SLAM3）使用
# 参考：https://docs.docker.com/engine/install/ubuntu/

set -e

echo "==> 卸载旧版本（若存在）"
sudo apt remove -y docker docker-engine docker.io containerd runc 2>/dev/null || true

echo "==> 安装依赖"
sudo apt update
sudo apt install -y ca-certificates curl gnupg

echo "==> 添加 Docker 官方 GPG 并添加 apt 源"
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "${VERSION_CODENAME:-$VERSION_ID}") stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

echo "==> 安装 Docker Engine"
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

echo "==> 启动并设置开机自启"
sudo systemctl start docker
sudo systemctl enable docker

echo "==> 当前用户加入 docker 组（免 sudo 运行 docker，需重新登录后生效）"
sudo usermod -aG docker "$USER" || true

echo ""
echo "Docker 安装完成。请任选其一："
echo "  1) 重新登录终端，或执行: newgrp docker"
echo "  2) 或之后用 sudo docker 运行"
echo ""
echo "拉取 UMI 所需镜像："
echo "  docker pull chicheng/openicc:latest    # 步骤 01 提取 GoPro IMU"
echo "  docker pull chicheng/orb_slam3:latest   # 步骤 02/03 建图与定位"
echo ""
echo "然后重新运行 SLAM 管道（把你的 session 目录换成实际路径）："
echo "  conda activate umi204"
echo "  python run_slam_pipeline.py <你的session目录>"
