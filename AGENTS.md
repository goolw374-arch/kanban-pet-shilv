# AGENTS.md · 看山桌宠（给 Gemini 的交接版）

更新：2026-12-06  
这是一份**交接用**项目约束，详细功能/文件说明见同目录 `交接说明.md`。

## 运行

```bat
启动看山.vbs
start-kanban.cmd
powershell -NoProfile -STA -ExecutionPolicy Bypass -File kanban-pet.ps1
```

- Windows PowerShell 5.1 + .NET/WPF；不需要 Python/Node。
- 必须 `-STA`；单实例 `Local\ShilvKanbanPet`，第二次启动直接退出是设计。
- 所有 `.ps1` 必须 **UTF-8 BOM**；改完跑 `_parse.ps1`。注意：任何编辑器/工具重写文件后 BOM 会丢，PowerShell 5.1 会按 GBK 解析中文并报随机的假语法错，务必检查前三字节 `EF BB BF`。

## 自检

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File kanban-pet.ps1 -SelfTest   # 期望 17/17；先退出桌宠
powershell -NoProfile -STA -ExecutionPolicy Bypass -File ui-selftest.ps1            # 期望 UI TEST OK，两张图 >20KB
powershell -NoProfile -STA -ExecutionPolicy Bypass -File bridge-selftest.ps1        # 期望 BRIDGE TEST OK 14/14
```

## 网页互通（拾律 v7.8）

桌宠启动时会拉起本地小服务（默认 `http://127.0.0.1:17890`），把网页版的 localStorage 全量镜像到 `%APPDATA%\ShilvKanban\shilv-store.json`：

- 🏡 院子按钮打开 `http://127.0.0.1:<port>/yard`，服务在 HTML 的 `</head>` 前注入 `lib\bridge-shim.js`，网页的 `localStorage` 被劫持到服务端存储，两边键值实时互通。
- `/yard` 永远直达页面（空库也不拦截）；迁移旧数据走 `/import`（也可直接双击 `导入旧数据.html`）。
- 桌宠四株花按名字对应网页诗词花：海棠→`garden-haitang`、菊→`garden-ju`、莲→`garden-lian`、兰→`garden-lan`；右键菜单「绑定网页里的花」可手动改绑（存 `webId` 到 `pet-garden.json`）。
- 桌宠的浇水/施肥/听花写回 `yhw_yard`（同日取大、跨日以新日期为准）；网页钱包 `sl_econ_v1` 只在花卡显示「金 N」，桌宠不记账。
- 关桌宠时服务随之退出；`kanban-pet.ps1 -NoBridge` 可跳过服务。配置在 `%APPDATA%\ShilvKanban\bridge.json`（`port`/`html`/`autoStart`），日志 `bridge.log`。
- 网页 HTML 默认找同目录 `拾律-v7.8-园林.html`、`拾律-v7.8-园林(2).html`，再找微信文件目录里的副本；换了路径改 `bridge.json` 的 `html`。

## 目录

| 路径 | 内容 |
|---|---|
| `kanban-pet.ps1` | 主入口：XAML、dot-source、`-SelfTest/-RigDebug/-UiTest`、定时器、ShowDialog |
| `lib/state.ps1` | care/garden、存档、花朵绘制、SelfTest |
| `lib/rig.ps1` | 四层 rig、两段 IK、浇水 |
| `lib/fx.ps1` | 特效：Warp/Hop/Notes/Water/Bloom/Fertilize/Pulse/Petal/Lean |
| `lib/ui.ps1` | UI：Bubble/Compose/Draw/Show/Water/Fertilize/Listen/Next/Walk/Status |
| `kanban.png` | 窗口贴图，必需 |
| `route2/layers/` | body/upperarm/forearm_hand/can |
| `walk-frames/` | 6 帧走路循环 |
| `frames-water/` | AI 浇水帧，仅兜底，正常不调用 |
| `ui-selftest.ps1` | UI 截图自检 |
| `bridge-server.ps1` | 互通服务：`/yard` 注入 shim、`/api/*`、合并写 store、单向写文件 |
| `lib/bridge.ps1` | 桌宠侧：启停服务、读 store、花绑定、写回 care |
| `lib/bridge-shim.js` | 注入网页的 localStorage 劫持脚本（同步 XHR + 2s 轮询） |
| `导入旧数据.html` | 迁移向导（也可由服务 `/import` 提供） |
| `bridge-selftest.ps1` | 互通自检（14 项，用临时目录和端口 17960） |
| `lib/bird.ps1` | 遛鸟：提笼动画、文曲星（知乎答案→五声音阶 WAV）、脚步/啾鸣等小声音 |
| `assets-bird/` | `cage-1.png`/`cage-2.png` 鸟笼两帧、`zhihu-answers.json` 知乎答案（示例，可替换） |
| `_parse.ps1` `_find_pet.ps1` `_shot_pet.ps1` `_click_pet.ps1` `_uia_click.ps1` | 测试辅助 |

## 当前行为

- 130×170 DIP（设计层 260×340 + Viewbox 0.5）；拖草帽移动，位置记忆。
- 八按钮：🎵 听花、💧 浇水、🌱 施肥、↻ 换花、🏡 院子、🐦 遛鸟、⚙ 设置、× 退出。
- 遛鸟：点 🐦（或菜单「遛鸟（提笼遛弯）」）提笼出门沿任务栏遛弯，笼子随步子摆 11°、图标两帧小鸟活动；再次点/再点菜单收起。开场气泡会说文曲星挑了哪篇知乎答案，并用五声音阶把它哼成旋律（`lib/bird.ps1` 合成 WAV 后 `SoundPlayer` 播放，不联网）。网页 `yhw_birds` 里有鸟时，气泡会用「带着<鸟名>出门遛弯」。
- 每日：水 5 次只润泽、肥 1 次 +2、听花 +1；满 6 分开花 6 瓣。
- 浇水走四层 rig + 两段 IK；AI 帧不调用；施肥/换花不跳；听花有音符+跳。
- 待机呼吸+眨眼；自由走动 6 帧循环、按方向翻转。

## 已知问题（优先）

1. **真实鼠标点 💧 有时没反应**；UIA `InvokePattern` 能触发。`RigHost`/`BlinkLayer`/`FxLayer` 已 `IsHitTestVisible=False`，`Tools` 层序正常；怀疑透明窗口命中或忙时保护。建议加窗口级 `PreviewMouseLeftButtonDown` 按坐标派发并写点击日志。
2. 拆分后 `-SelfTest` 曾无输出；先退出桌宠，检查 `lib/state.ps1` dot-source 与 `$SelfTest` 分支。
3. UI 自检目前只查文件大小，建议补卡片/宠物/按钮区域像素断言。
4. `frames-water` AI 帧与原图有轻微换脸，仅兜底；3D 原型 `3d/` 已放弃，网页版 `web/` 不在本包。

## 不要碰

- 7.5MB `拾律-v7.6-桌面花灯演示.html`（含 AI Key）不要带进来。
- `kanban.png` 不要改名/删除。
- `FxLayer` 必须在 `CharacterHost`/`ComposeCard` 之后、`Tools` 之前。
- `RigHost`/`BlinkLayer`/`FxLayer` 保持 `IsHitTestVisible=False`。
- 不要打包 `%APPDATA%\ShilvKanban` 运行状态。

## 验收

1. 双击 `启动看山.vbs`：130×170 窗口，无任务栏图标。
2. 真实鼠标点 💧：水壶单独动、水落左下花盆、约 2s 恢复。
3. 🌱 不跳、↻ 花瓣落地不转盆、🎵 音符+跳。
4. `-SelfTest` 17/17；`ui-selftest.ps1` 两张图 >20KB。
5. 退出后无残留；重复启动只留一个窗口。
