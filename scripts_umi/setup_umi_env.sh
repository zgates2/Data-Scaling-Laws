#!/usr/bin/env bash
# UMI 环境准备脚本（复现 Universal Manipulation Interface 论文）
# 建议在 Ubuntu 22.04 下运行；需已安装 Docker 并完成 linux-postinstall。

set -e
cd "$(dirname "$0")/.."
REPO_ROOT="$(pwd)"

echo "==> 1. 系统依赖 (需 sudo)"
sudo apt install -y libosmesa6-dev libgl1-mesa-glx libglfw3 patchelf

echo "==> 2. Docker 镜像 (SLAM 管道依赖)"
for img in chicheng/orb_slam3:latest chicheng/openicc:latest; do
  if docker image inspect "$img" &>/dev/null; then
    echo "  已存在: $img"
  else
    echo "  拉取: $img"
    docker pull "$img"
  fi
done

echo "==> 3. Conda 环境 (umi204)"
if conda env list | grep -q '^umi204 '; then
  echo "  环境 umi204 已存在，跳过创建。若要重建: conda env remove -n umi204"
else
  if command -v mamba &>/dev/null; then
    mamba env create -f "$REPO_ROOT/conda_environment.yaml"
  else
    conda env create -f "$REPO_ROOT/conda_environment.yaml"
  fi
fi

echo ""
echo "环境准备完成。激活环境："
echo "  conda activate umi204"
echo ""
echo "可选（仅真机评估）："
echo "  sudo apt install libspnav-dev spacenavd"
echo "  sudo systemctl start spacenavd"
