#!/usr/bin/env bash
# 对 SLAM 输出生成 ReplayBuffer (dataset.zarr.zip)
# 用法: bash scripts_umi/generate_zarr_example.sh [session_dir]
# 默认 session_dir=example_demo_session

set -e
cd "$(dirname "$0")/.."
SESSION_DIR="${1:-example_demo_session}"
OUTPUT_ZARR="${SESSION_DIR}/dataset.zarr.zip"

if [[ ! -d "$SESSION_DIR" ]]; then
  echo "错误: 目录不存在: $SESSION_DIR"
  echo "请先运行: bash scripts_umi/download_and_run_slam.sh"
  exit 1
fi
if [[ ! -f "$SESSION_DIR/dataset_plan.pkl" ]]; then
  echo "错误: 未找到 $SESSION_DIR/dataset_plan.pkl，请先完成 SLAM 管道 (run_slam_pipeline.py)"
  exit 1
fi

echo "==> 生成 Zarr: $OUTPUT_ZARR"
python scripts_slam_pipeline/07_generate_replay_buffer.py \
  -o "$OUTPUT_ZARR" \
  "$SESSION_DIR"

echo "==> 完成。训练示例: python train.py --config-name=train_diffusion_unet_timm_umi_workspace task.dataset_path=$OUTPUT_ZARR"
