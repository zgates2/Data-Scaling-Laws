# 数据流水线各模块功能说明

本文档说明从 GoPro 原始视频到可训练数据集、再到策略训练与真机评估的完整流程中，**每一个部分的作用**。

---

## 一、顶层入口脚本


| 脚本                            | 功能                                                                                                                                                                                                  |
| ----------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `**run_slam.sh`**             | 对指定任务目录跑完整 SLAM 流水线（见下方 `run_slam_pipeline.py`），跑完后停止所有 Docker 容器。需先修改 `task_name`（如 `pour_water` / `arrange_mouse` / `fold_towel` / `unplug_charger`），并保证 `data/dataset/${task_name}/` 下已放好原始 MP4。 |
| `**run_generate_dataset.sh**` | 在 SLAM 流水线完成后，根据生成的 `dataset_plan.pkl` 把多 session 数据打成 **ReplayBuffer** 格式的 `dataset.zarr.zip`，供 diffusion policy 训练使用。同样需设置 `task_name`。                                                           |
| `**eval.sh`**                 | 在真机上加载已训练策略并执行评估；可通过 `temporal_agg`、`-j` 等参数控制时序集成与初始关节位姿。                                                                                                                                          |


---

## 二、SLAM 流水线主控：`run_slam_pipeline.py`

**作用**：按固定顺序调用 `scripts_slam_pipeline/` 下 00～06 共 7 个子步骤，把「原始视频 + IMU」变成「带相机轨迹、ArUco、标定结果和 dataset plan」的 session 数据。

**用法**：`python run_slam_pipeline.py <session_dir> [<session_dir> ...]`  
可选：`-c / --calibration_dir` 指定标定目录，默认用 `example/calibration/`。

---

## 三、SLAM 流水线各步骤（00～06）

### 00_process_videos.py

**功能**：整理原始 MP4，为后续步骤准备目录结构。

- 若 `session_dir/raw_videos/` 不存在：创建该目录，并把 session 下所有 `.mp4`/`.MP4` 移入 `raw_videos/`。
- 若不存在 `raw_videos/mapping.mp4`：将**体积最大**的一个 MP4 重命名为 `mapping.mp4`（用于建图）。
- 若不存在 `raw_videos/gripper_calibration/`：按**相机序列号**选每个相机**时间最早**的一条视频，移入 `gripper_calibration/`，用于夹爪标定。
- 遍历 `raw_videos/` 下所有 MP4，根据 **exif 中的相机序列号**和 **视频起始时间** 创建 `demos/` 下的子目录（如 `demo_<serial>_<时间>`、`mapping`、`gripper_calibration_<serial>_<时间>`），将每个视频移入对应目录并命名为 `raw_video.mp4`，并在原位置创建指向新路径的符号链接。

**依赖**：需为 GoPro 拍摄的 MP4（含 `QuickTime:CameraSerialNumber` 等元数据）；使用 `exiftool`、`mp4_get_start_datetime` 等。

---

### 01_extract_gopro_imu.py

**功能**：将每个 demo 目录下的 `raw_video.mp4` 中的 GoPro 内嵌 IMU 数据提取为 `imu_data.json` 文件。

- 遍历 `session_dir/demos/` 内含有 `raw_video.mp4` 的所有子目录。
- 对于还未存在 `imu_data.json` 的目录，利用 **Docker**，运行 `chicheng/openicc:latest` 容器中的 `extract_metadata_single.js`，从 MP4 中提取 IMU 数据，生成同目录下的 `imu_data.json`。
- 支持多线程处理，线程数默认等于 CPU 核心数，可加速处理多个 demo。

**依赖**：Docker 环境，GoPro 拍摄的原始 MP4（含 IMU 元数据）。

---

### 02_create_map.py

**功能**：用 **mapping** 视频和其 IMU，在 Docker 里跑 **ORB-SLAM3 单目+惯性**，生成全局地图文件 `map_atlas.osa`。

- 输入：`demos/mapping/`（需包含 `raw_video.mp4`、`imu_data.json`）。
- 可选生成 `slam_mask.png`（遮挡夹爪/镜面等区域，避免参与特征点提取）。
- 通过 Docker 镜像 `chicheng/orb_slam3:latest` 运行 ORB_SLAM3 Monocular-Inertial 示例，输出地图写到指定 `--map_path`（默认 `mapping/map_atlas.osa`）。

**依赖**：01 已为 mapping 目录生成 IMU；Docker。

---

### 03_batch_slam.py

**功能**：对 **所有 demo**（含 mapping）在已有地图上做 **批量定位**，得到每条视频的相机轨迹。

- 输入：`demos/` 目录、上一步的 `map_atlas.osa`。
- 对每个含 `raw_video.mp4` 的 demo 目录，在 Docker 中跑 ORB-SLAM3，使用同一张地图，输出该条视频的 `camera_trajectory.csv`（或 mapping 的 `mapping_camera_trajectory.csv`）。
- 支持多线程；可配置超时、最大丢失帧数等。

**依赖**：02 生成的地图；01 为每个 demo 生成的 IMU。

---

### 04_detect_aruco.py

**功能**：在每条视频的每一帧上**检测 ArUco 标记**，得到夹爪/物体上标记的位姿，写出 `tag_detection.pkl`。

- 输入：`demos/`、相机内参 JSON（2.7k）、ArUco 配置 YAML。
- 对每个 demo 的 `raw_video.mp4` 调用 `scripts/detect_aruco.py`，输出同目录下的 `tag_detection.pkl`。
- 用于后续把 SLAM 相机轨迹与夹爪上的标记对齐，以及夹爪开合等标定。

**依赖**：03 生成的轨迹不是本步输入，但 05/06 依赖本步的 pkl；标定目录中的 `gopro_intrinsics_2_7k.json`、`aruco_config.yaml`。

---

### 05_run_calibrations.py

**功能**：运行两类标定，把 **SLAM 坐标系** 与 **世界/机器人坐标系** 对齐，并得到夹爪开合等参数。

1. **SLAM–Tag 标定**（`scripts/calibrate_slam_tag.py`）
  - 输入：mapping 的 `tag_detection.pkl`、`camera_trajectory.csv`（或 `mapping_camera_trajectory.csv`）。  
  - 输出：`demos/mapping/tx_slam_tag.json`（SLAM 系到 ArUco 标记系的变换，用于把轨迹转到“世界”系）。
2. **夹爪范围标定**（`scripts/calibrate_gripper_range.py`）
  - 对每个 `gripper_calibration_*` 目录，用其 `tag_detection.pkl` 计算夹爪开合与像素/物理的对应关系。  
  - 输出：各 gripper_calibration 目录下的 `gripper_range.json`。

**依赖**：03 的轨迹；04 的 `tag_detection.pkl`。

---

### 06_generate_dataset_plan.py

**功能**：根据**时间戳**把多路相机视频**匹配成多相机 demo**，并利用 SLAM 轨迹、ArUco、标定结果，为每一帧计算**相机位姿、夹爪位姿、夹爪宽度**等，生成 **dataset_plan.pkl**。

- 读取 demos 下所有带 `camera_trajectory.csv` 和 `tag_detection.pkl` 的视频，按相机序列号、起止时间建表。
- 按时间将同一时间段内、不同相机的视频配成「一条 demo」的多个视角。
- 利用 05 的 `tx_slam_tag.json`、各 demo 的轨迹和 tag 检测结果，插值得到每帧的：
  - 相机在世界系下的位姿；
  - 夹爪（末端）位姿、夹爪宽度等。
- 过滤过短的片段，按任务需求生成可采样的 **episode 列表**（含每帧的相机、夹爪、时间等），写入 `session_dir/dataset_plan.pkl`。

**依赖**：03～05 全部输出；标定与 ArUco 配置。

---

## 四、生成训练用 ReplayBuffer：07_generate_replay_buffer.py

**功能**：读取一个或多个 session 的 **dataset_plan.pkl**，解码视频帧、应用标定与裁剪/镜像等，把 **图像 + 动作（关节/夹爪等）** 写入 **Zarr 格式的 ReplayBuffer**（即 `dataset.zarr.zip`），并生成 `count.txt` 等，供 diffusion policy 训练脚本直接加载。

- 输入：一个或多个 session 目录（或通过 `--task_name` + `--env_number` / `--object_number` 自动展开为多 env/object 路径）。
- 对 plan 中每个 episode：按时间戳从对应 `raw_video.mp4` 取帧，根据标定做去畸变/裁剪/镜像等，写入 ReplayBuffer 的 image 数组；同时把该帧对应的动作（来自 plan 中的位姿与夹爪宽度）写入 action 等 key。
- 输出：`-o` 指定的 zarr 路径（如 `data/dataset/pour_water/dataset.zarr.zip`）；同目录下可有 `count.txt` 记录各 session 的 episode 数量。

**常用参数**：`-o` 输出路径、`-or` 输出分辨率、`-nm` 禁用镜面、`-n` 并行数、`--task_name` / `--env_number` / `--object_number` 用于多环境多物体结构。

---

## 五、训练与评估相关


| 部分                                    | 功能                                                                                                                                                                                                               |
| ------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `**train_scripts/<task_name>.sh`**    | 调用 diffusion policy 训练脚本，读取 `data/dataset/<task_name>/dataset.zarr.zip`（及 count 等），训练策略。可通过 `policy.obs_encoder.model_name`、`task.dataset.dataset_idx`、`task.dataset.use_ratio` 等控制视觉编码器、环境/物体子集、演示比例，以复现数据缩放曲线。 |
| `**visualize_dataset.py**`            | 加载指定任务的 `dataset.zarr.zip` 和 `count.txt`，把每个 episode 的某一帧（如起始帧）保存为图片，用于快速检查数据是否正确。                                                                                                                               |
| `**example/eval_robots_config.yaml**` | 真机评估时机械臂的配置（如初始关节角等）；`eval.sh` 中 `-j` 会用到这里的初始位姿。                                                                                                                                                                |
| `**example/calibration/**`            | 默认标定目录：GoPro 内参（如 `gopro_intrinsics_2_7k.json`）、ArUco 配置（如 `aruco_config.yaml`）等，被 `run_slam_pipeline.py` 和 04、06 等步骤使用。                                                                                         |


---

## 六、数据流简图

```
GoPro MP4 (raw_videos/)
    │
    ├─ 00_process_videos → demos/{mapping, demo_*, gripper_calibration_*}/
    │                         每个目录一个 raw_video.mp4
    ├─ 01_extract_gopro_imu → 每个目录增加 imu_data.json
    ├─ 02_create_map       → demos/mapping/map_atlas.osa
    ├─ 03_batch_slam       → 每个目录增加 camera_trajectory.csv
    ├─ 04_detect_aruco     → 每个目录增加 tag_detection.pkl
    ├─ 05_run_calibrations → mapping/tx_slam_tag.json, gripper_calibration_*/gripper_range.json
    ├─ 06_generate_dataset_plan → session_dir/dataset_plan.pkl
    │
run_generate_dataset.sh
    │
    └─ 07_generate_replay_buffer → dataset.zarr.zip (+ count.txt)
            │
            ├─ train_scripts/*.sh → 训练策略
            └─ eval.sh            → 真机评估
```

---

## 七、使用顺序小结

1. 把同一任务的 GoPro MP4 放到任务目录（如 `data/dataset/pour_water/` 或你指定的 session 路径）。
2. 修改 `run_slam.sh` 中的 `task_name`，运行 `bash run_slam.sh`（即跑完 00～06）。
3. 运行 `bash run_generate_dataset.sh`，生成 `dataset.zarr.zip`。
4. （可选）`python visualize_dataset.py` 检查数据。
5. 进入 `train_scripts/` 运行对应 `bash <task_name>.sh` 做训练。
6. 真机评估时下载官方权重或使用自己训练的权重，运行 `bash eval.sh`。

如需自定义标定或只跑其中某几步，可直接调用对应脚本并查看其 `--help` 和参数说明。