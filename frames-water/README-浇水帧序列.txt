# 浇水帧序列（路线一 · AI 版）

## 当前来源

- 视频：`C:\Users\Administrator\Documents\Codex\2026-12-05\2-1-1-0-0-0\outputs\watering_dog_2s.mp4`
- 规格：300×300、30fps、2.0s、H.264
- 处理：
  - `ffmpeg fps=15,scale=300:300,chromakey=0x00B140:0.12:0.03` 抠掉绿幕；
  - 只对半透明边缘做绿色 despill，保留围裙/水壶的绿色；
  - 输出 30 帧 `frame_00.png … frame_29.png`，15fps。

## 播放逻辑

- 点 💧：`Start-WaterFrames` 逐帧替换 `Kanban.Source`，约 2s；
- 播放期间 `PotHost` 自动隐藏，避免和帧里左下角的花盆重叠；
- 播完：恢复 `kanban.png`、恢复 `PotHost`、状态回 `idle`；
- `frames-water` 为空/被删时，自动回退到旧的 `Invoke-Water` 局部变形。

## 已知差异

- AI 重绘后，宠物的帽子/脸/围裙、左下花盆和原图有轻微差异，这是路线一的正常代价。
- 花盆/花在 AI 帧里是固定的；WPF 里真正的花种/花瓣数仍由 `PotHost` 状态决定，但播放这 2s 时被帧盖住。
- 如果要求“宠物完全不变、只有手臂和水壶动”，需要走路线二：拆身体/上臂/前臂/水壶 + 两段 IK。

## 替换成新 AI 帧

1. 新视频保持 300×300、2s、纯绿背景 #00B140；
2. 跑：
   `ffmpeg -y -i 新视频.mp4 -vf "fps=15,scale=300:300,format=rgb24,chromakey=0x00B140:0.12:0.03,format=rgba" -frames:v 30 frames-water/frame_%02d.png`
3. 如边缘有绿边，再跑 `python` 对半透明边缘做 despill（当前版本已做）。
