# 看山桌宠 · 拾律

刘看山，一只住在桌面上的北极狐花农。130×170 的透明小窗，拖草帽能挪位置，点按钮给花浇水、施肥、听一首小曲，养满 6 分就开花；提上鸟笼还能出门遛弯。

同时，它能和你浏览器里的「拾律」网页互通：网页里养的花、钱包和心事记录会同步到桌宠，桌宠的照顾也会写回网页。

- 纯 Windows PowerShell 5.1 + WPF，**不需要 Python / Node**
- 单实例运行，进程内自带一个本地小服务（默认 `127.0.0.1:17890`）负责网页互通

## 运行

```bat
启动看山.vbs          :: 推荐，无黑框
start-kanban.cmd      :: 备用
powershell -NoProfile -STA -ExecutionPolicy Bypass -File kanban-pet.ps1
```

要求：Windows 10/11 + PowerShell 5.1（系统自带）。

## 八个按钮（右侧从上到下）

| 按钮 | 作用 |
|---|---|
| 🎵 听花 | 放一小段声音，看山跳一下，开一朵音符 |
| 💧 浇水 | 水壶单独倾斜，水从壶嘴落进脚边花盆 |
| 🌱 施肥 | 壶嘴慢慢转到花盆上方，倒一股液肥，不跳 |
| ↻ 换花 | 旧花谢、花瓣落地，新花从土里长出来 |
| 🏡 院子 | 打开本地服务托管的「拾律」网页 |
| 🐦 遛鸟 | 提笼沿任务栏遛弯：笼子随步子摆、小鸟活动；气泡里说文曲星挑了哪篇知乎答案，并把它哼成五声音阶旋律 |
| ⚙ 设置 | 动作与绑定菜单（含「遛鸟（提笼遛弯）」） |
| × 退出 | 关掉桌宠（本地服务随之退出） |

## 每天怎么养

- 每朵花每天浇水 5 次（只润泽，不涨成长）、施肥 1 次（+2）、听花 +1
- 成长满 6 分开花，6 片花瓣
- 第二天次数重置，成长与开花状态保留
- 右键看山还有「听这朵花 / 遛鸟（提笼遛弯）/ 绑定网页里的花 / 打开院子 / 回到右下角」等菜单

## 网页互通

点 🏡 院子 → `http://127.0.0.1:17890/yard`。服务在页面返回前注入 `lib\bridge-shim.js`，把网页的 `localStorage` 劫持到 `%APPDATA%\ShilvKanban\shilv-store.json`，于是两边读写同一份数据。

- 四株花按名字绑定网页诗词花：海棠 / 菊 / 莲 / 兰 → `garden-haitang / garden-ju / garden-lian / garden-lan`，可在右键菜单手动改
- 桌宠的浇水 / 施肥 / 听花写回网页的 `yhw_yard`（同日取大、跨日以新日期为准）
- 网页钱包 `sl_econ_v1` 只读显示在花卡上「金 N」，桌宠不记账
- 旧版网页的数据用 `导入旧数据.html` 迁移：在旧页面控制台导出一段 JSON 贴进去即可
- 配置：`%APPDATA%\ShilvKanban\bridge.json`（`port` / `html` / `autoStart`）；日志：`bridge.log`
- 不想要互通时用 `kanban-pet.ps1 -NoBridge` 启动

网页文件默认找仓库根目录的 `拾律-v7.8-园林.html`，其次看环境变量 `SHILV_HTML`，再其次看 `bridge.json` 的 `html` 字段。

## 自检

```powershell
# 先退出正在运行的桌宠
powershell -NoProfile -STA -ExecutionPolicy Bypass -File kanban-pet.ps1 -SelfTest     # 期望 17 项全过
powershell -NoProfile -STA -ExecutionPolicy Bypass -File bridge-selftest.ps1          # 期望 BRIDGE TEST OK 14/14
powershell -NoProfile -STA -ExecutionPolicy Bypass -File ui-selftest.ps1              # 截图自检，两张图 >20KB
```

## 目录

| 路径 | 内容 |
|---|---|
| `kanban-pet.ps1` | 主入口：XAML、dot-source、定时器、`-SelfTest` |
| `lib/state.ps1` | 存档、花的状态机、花朵绘制 |
| `lib/rig.ps1` | 四层骨架、两段 IK、浇水动作 |
| `lib/fx.ps1` | 跳跃 / 音符 / 水花 / 开花 / 花瓣等特效 |
| `lib/ui.ps1` | 气泡、花卡、按钮、走动、状态提示 |
| `lib/bridge.ps1` | 互通：启停服务、读写 store、花绑定、写回照顾数据 |
| `lib/bridge-shim.js` | 注入网页的 localStorage 劫持脚本 |
| `bridge-server.ps1` | 互通服务：`/yard`、`/api/*`、合并写入 |
| `bridge-selftest.ps1` | 互通自检（用临时目录和端口 17960） |
| `导入旧数据.html` | 旧网页数据迁移向导 |
| `kanban.png` | 窗口贴图，必需 |
| `route2/layers/`、`walk-frames/`、`frames-water/` | 角色分层、走路帧、浇水兜底帧 |

## 开发注意

- 所有 `.ps1` 必须是 **UTF-8 BOM**。PowerShell 5.1 会把无 BOM 的中文文件按 GBK 解析，报位置随机的假语法错；改完用 `_parse.ps1` 校验
- 必须 `-STA`；单实例互斥名 `Local\ShilvKanbanPet`
- 存档在 `%APPDATA%\ShilvKanban`，不进仓库
- `AGENTS.md` 是给维护者的约束与已知问题清单，`交接说明.md` 是更细的交接文档

## 许可

未声明许可证（保留所有权利）。需要开源许可的话可以自己加，比如 MIT。
