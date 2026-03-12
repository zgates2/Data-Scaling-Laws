#!/usr/bin/env bash
# 下载 UMI 官方示例数据并运行完整 SLAM 管道（00～06）
# 使用前请先激活 conda 环境：conda activate umi204

set -e
cd "$(dirname "$0")/.."
REPO_ROOT="$(pwd)"
SESSION_DIR="${1:-example_demo_session}"

if [[ ! -d "$SESSION_DIR" ]] || [[ -z "$(ls -A "$SESSION_DIR" 2>/dev/null)" ]]; then
  echo "==> 下载官方示例数据到 $SESSION_DIR"
  wget --recursive --no-parent --no-host-directories --cut-dirs=2 --relative --reject="index.html*" \
    "https://real.stanford.edu/umi/data/example_demo_session/" || true
  if [[ -d example_demo_session ]]; then
    SESSION_DIR="example_demo_session"
  else
    echo "错误: 未找到 example_demo_session，请检查网络或手动下载到 $SESSION_DIR"
    exit 1
  fi
else
  echo "==> 使用已有目录: $SESSION_DIR"
fi

echo "==> 运行 SLAM 管道: $SESSION_DIR"
python run_slam_pipeline.py "$SESSION_DIR"

echo "==> SLAM 完成。生成 Zarr 请运行: bash scripts_umi/generate_zarr_example.sh $SESSION_DIR"
