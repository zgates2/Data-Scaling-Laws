# 复现 Universal Manipulation Interface (UMI) 论文

本仓库已包含 UMI 代码与 SLAM 管道。按下列步骤可在本地复现 UMI 的软件与数据流程。

## 一、环境准备

**系统**：建议 Ubuntu 22.04。

1. **Docker**  
   安装 [Docker](https://docs.docker.com/engine/install/ubuntu/) 并完成 [linux-postinstall](https://docs.docker.com/engine/install/linux-postinstall/)。

2. **一键环境脚本**（安装系统依赖、拉取 Docker 镜像、创建 conda 环境）：
   ```bash
   bash scripts_umi/setup_umi_env.sh
   ```
   或手动执行：
   ```bash
   sudo apt install -y libosmesa6-dev libgl1-mesa-glx libglfw3 patchelf
   docker pull chicheng/orb_slam3:latest
   docker pull chicheng/openicc:latest
   mamba env create -f conda_environment.yaml   # 或 conda env create -f conda_environment.yaml
   ```

3. **激活环境**：
   ```bash
   conda activate umi204
   ```

## 二、下载示例数据并运行 SLAM

```bash
conda activate umi204
bash scripts_umi/download_and_run_slam.sh
```

该脚本会下载官方 `example_demo_session`、运行完整 SLAM 管道（00～06），并生成 `dataset_plan.pkl`。

## 三、生成训练用 Zarr (ReplayBuffer)

在 SLAM 完成后：

```bash
conda activate umi204
bash scripts_umi/generate_zarr_example.sh
```

或直接指定 session 目录：

```bash
python scripts_slam_pipeline/07_generate_replay_buffer.py \
  -o example_demo_session/dataset.zarr.zip \
  example_demo_session
```

也可直接使用官方已处理 cup-in-the-wild 数据：

```bash
wget https://real.stanford.edu/umi/data/zarr_datasets/cup_in_the_wild.zarr.zip
```

## 四、训练 Diffusion Policy (UMI 配置)

单卡（例如 RTX 3090 24GB）：

```bash
conda activate umi204
bash scripts_umi/train_umi_cup.sh
```

或手动指定数据路径：

```bash
python train.py --config-name=train_diffusion_unet_timm_umi_workspace \
  task.dataset_path=example_demo_session/dataset.zarr.zip
```

多卡需先 `accelerate config`，再：

```bash
accelerate launch --num_processes <ngpus> train.py \
  --config-name=train_diffusion_unet_timm_umi_workspace \
  task.dataset_path=example_demo_session/dataset.zarr.zip
```

## 五、真机评估（可选）

需按 [UMI Hardware Guide](https://docs.google.com/document/d/1TPYwV9sNVPAi0ZlAupDMkXZ4CA1hsZx7YDMSmcEy6EU) 搭建硬件，并配置 `example/eval_robots_config.yaml`（机械臂 IP、夹爪等）。

1. 下载预训练权重：
   ```bash
   wget https://real.stanford.edu/umi/data/pretrained_models/cup_wild_vit_l_1img.ckpt
   ```

2. 运行评估：
   ```bash
   bash scripts_umi/eval_umi_real.sh
   ```
   或：
   ```bash
   python eval_real.py --robot_config=example/eval_robots_config.yaml \
     -i cup_wild_vit_l_1img.ckpt -o data/eval_cup_wild_example
   ```
   启动后用 SpaceMouse 控制，按 **C** 启动策略、**S** 停止。

## 与 Data-Scaling-Laws 的区分

| 目标 | 数据 | 数据集生成 | 训练 / 评估 |
|------|------|------------|-------------|
| **复现 UMI** | example_demo_session 或 cup_in_the_wild.zarr | 本页第三节 或 直接下载 zarr | train.py (train_diffusion_unet_timm_umi_workspace)，eval_real.py |
| **复现 Data Scaling Laws** | data/dataset/{pour_water, arrange_mouse, fold_towel, unplug_charger}/ | run_slam.sh → run_generate_dataset.sh | train_scripts/\<task\>.sh，eval.sh |

更多细节见仓库根目录的 `PIPELINE_OVERVIEW.md` 与 [UMI 官方仓库](https://github.com/real-stanford/universal_manipulation_interface)。
