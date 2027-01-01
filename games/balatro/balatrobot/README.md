# BalatroBot · 全成就无屏 JSON-RPC 接口与自动化策略

基于开源项目 [coder/balatrobot](https://github.com/coder/balatrobot)（MIT 协议）二次开发的无屏（No Computer Use）JSON-RPC 2.0 游戏控制模组与全成就推进工具集。适用于 Windows x64 Steam 版 Balatro `1.0.1o-FULL`（Build 17459173）、[Lovely 0.10.0](https://github.com/ethangreen-dev/lovely-injector/releases/tag/v0.10.0) 与 [Steamodded 26.1002.0](https://github.com/Steamodded/smods)，原生联动同仓库的 [Joker Weights 1.0.2](../joker-weights/) 小丑权重模组。

采用 **Code-as-Policy（本地策略闭环）** 架构：对局运行期大模型推理 Token 消耗为 **0**，无需截图 OCR 或前台键鼠模拟，支持在 **32 倍速无头（Headless）静音模式**下后台自动完成 31/31 Steam 全成就、340/340 全图鉴、20/20 全挑战、15/15 全牌组金注与 150/150 小丑全金贴（`Completionist++`）。

---

## 核心特性

- **无屏 JSON-RPC 2.0 接口**：默认在本地 `http://127.0.0.1:12346/`（可通过环境变量 `BALATROBOT_PORT` 修改）暴露完整牌局状态与合法操作回调，不抢占鼠标键盘与窗口焦点。
- **纯原版公平规则与玩家设置保护**：
  - 默认彻底禁用上游 `add` / `set` 等改档作弊接口（仅当显式设置开发环境变量 `BALATROBOT_ALLOW_CHEATS=1` 时才注册测试接口），所有出牌、弃牌、重排、购卖卡、开包均走游戏原生合法回调。
  - 普通从 Steam 启动时不改动音量、着色器、CRT 与游戏倍速；通过脚本开启 32x 极速跑局模式时，自动拦截 `G:save_settings()`，确保解锁成就落盘 `settings.jkr` 时始终保留玩家原有的音量、画面与窗口设置。
- **实时热联动 Joker Weights**：新增 `weights` 接口直连已安装的 `JokerWeights 1.0.2`，支持在对局中途（如进入商店或跳过负片标签前）毫秒级热切换候选池权重（最高 50 倍）并同步至 `JokerWeights.txt`，不改原版稀有度基础掉率与解锁门槛。
- **针对高难对局与全金贴的底层修复**：
  - 修复上游打开补充包时牌库+手牌残牌不足 `hand_limit` 导致的等待死锁；
  - 修复 `buy` 接口在 `5/5` 满槽位时拦截购买商店 **负片（Negative）小丑** 的限制；
  - 扩展 `sell` 接口支持在 **补充包打开状态（`SMODS_BOOSTER_OPENED`）** 与 **盲注选择状态（`BLIND_SELECT`）** 直接出售非永恒小丑/消耗牌，解决满槽开出《灵魂》无法腾位接传奇小丑的问题。

---

## 目录结构

| 路径 | 说明 |
| --- | --- |
| `src/` | 游戏内 Steamodded / Lovely 模组源码（HTTP JSON-RPC 2.0 服务、操作接口、成就/图鉴规划器与游戏内只读算分器） |
| `scripts/agent.py` | 通用无屏命令行控制器与自动驾驶脚本（支持自动检测 Steam 路径启动游戏、进度查询、单步 RPC 调用、常规成就/全挑战/全金注推进） |
| `scripts/cpp_factory.py` | **两阶段「全金贴工厂」**（专为 `Completionist++` 150/150 小丑金贴设计的高吞吐自动化策略引擎） |
| `scripts/build.ps1` | PowerShell 7 自动化测试与 Vortex / 手动双用 ZIP 打包脚本 |
| `tests/` | 基于游戏内置 `lua51.dll` 或本地 LuaJIT 运行的离线单元与模拟测试 |

---

## 安装指南

### 1. 备份存档（强烈建议）

首次运行自动化脚本前，请先退出游戏并在 PowerShell 中备份存档目录：

```powershell
Copy-Item -Recurse "$env:APPDATA\Balatro" "$env:APPDATA\Balatro_Backup_$(Get-Date -Format 'yyyyMMdd_HHmm')"
```

### 2. 安装前置依赖

1. **Lovely 0.10.0**：从 [Lovely 官方发布页](https://github.com/ethangreen-dev/lovely-injector/releases/tag/v0.10.0) 下载 Windows x64 压缩包，将 `winmm.dll` 放到 `Balatro.exe` 同级目录。
2. **Steamodded 26.1002.0**：从 [Steamodded 发布页](https://github.com/Steamodded/smods/releases) 下载并解压至 `%APPDATA%\Balatro\Mods\`（若希望开启模组时同步解锁 Steam 成就，可在游戏内 **Mods → Steamodded → Config** 将成就选项设为允许解锁，或在 `%APPDATA%\Balatro\config\Steamodded.jkr` 中确保 `["achievements"]=3`）。
3. **Joker Weights 1.0.2**（推荐同时安装以启用动态权重策略）：可直接从 [NexusMods · Joker Weights (#1074)](https://www.nexusmods.com/balatro/mods/1074) 下载安装，说明见同仓库 [Joker Weights 文档](../joker-weights/)。

### 3. 安装 BalatroBot（NexusMods / Vortex 或手动二选一）

- **获取安装包**：前往 **[NexusMods · BalatroBot (#1075)](https://www.nexusmods.com/balatro/mods/1075)** 下载（支持网页一键拉起 Vortex），也可在本目录执行 `pwsh ./scripts/build.ps1` 本地构建生成 `artifacts/BalatroBot-1.0.0-Public.zip`。
- **方式 A · NexusMods + Vortex 一键导入**：在 Vortex 中启用 [Balatro Vortex Extension](https://www.nexusmods.com/site/mods/1315)（1.1.2 已测），在 [NexusMods 页面](https://www.nexusmods.com/balatro/mods/1075) 的 Files 标签页直接点击 **Mod Manager download**，或在 Vortex Mods 页点击 **Install From File** 选择 `BalatroBot-1.0.0-Public.zip`，启用并部署。
- **方式 B · 手动解压**：在 NexusMods 页面点击 **Manual download** 下载压缩包，将 `BalatroBot-1.0.0-Public.zip` 内的 `BalatroBot` 文件夹直接解压到 `%APPDATA%\Balatro\Mods\`，确保路径为 `%APPDATA%\Balatro\Mods\BalatroBot\balatrobot.lua`。

---

## 使用指南：从零推进 31/31 全成就

配套脚本仅依赖 **Python 3.10+** 标准库（零第三方 `pip` 依赖），会自动从 Windows 注册表与 Steam `libraryfolders.vdf` 定位 `Balatro.exe`（也可通过 `--game-dir` 或环境变量 `BALATRO_DIR` 手动指定）。

在仓库 `games/balatro/balatrobot` 目录下（若通过 NexusMods / Release 安装包部署，配套脚本也已随包附带在 `%APPDATA%\Balatro\Mods\BalatroBot` 目录下）打开终端：

### 第一步：启动无头极速服务并查看档案进度

```powershell
# 1. 以 32x 极速、静音、无头（隐藏渲染窗口）模式后台启动游戏
python ./scripts/agent.py launch --gamespeed 32 --headless

# （可选）若想在前台窗口实时观看 AI 出牌过程，去掉 --headless 即可：
# python ./scripts/agent.py launch --gamespeed 16

# 2. 查看当前存档的 31 项成就、未发现图鉴、20 项挑战、15 牌组注度与 150 金贴进度
python ./scripts/agent.py status
```

### 第二步：推进常规成就、340 全图鉴、20 全挑战与 15 牌组金注

```powershell
# 自动根据当前缺失项热更新 JokerWeights 并连续跑局推进（含无小丑牌挑战顺子+塔罗修牌库策略）
python ./scripts/agent.py autopilot --goal auto --max-steps 500

# 也可指定单项成就目标（如 shattered / astronomy / roi / _100000k / completionist_plus）并在解锁后立即停机：
python ./scripts/agent.py autopilot --goal roi --max-steps 500 --stop-on-unlock
```

### 第三步：运行两阶段「全金贴工厂」冲刺 150/150 `Completionist++`

当常规牌组金注已解锁（至少打通方格牌组与浮雕牌组金注）后，直接运行 `cpp_factory.py`（若后台未启动游戏，脚本会自动拉起 32x 无头进程，并在跑完或 `Ctrl+C` 时干净关闭）：

```powershell
# 后台 32x 无头模式连续刷金贴（默认运行 180 分钟，达成 31/31 全成就后自动提前结束并退出）
python ./scripts/cpp_factory.py --minutes 180

# 若想弹出游戏窗口实时观看刷金贴过程，加上 --visible：
python ./scripts/cpp_factory.py --minutes 60 --visible
```

`cpp_factory.py` 内置的三大自动化机制：
1. **阶段一（方格牌组金注 · 负片扩槽一局多贴）**：前中期锁定 `笑脸 + 照片 + 挂票 + 蓝图 + 头脑风暴` 同花连乘核心，`rearrange` 自动将带玻璃/倍率增强的最高人头牌排至最左侧；战力成型后或跳过 `tag_negative`（负片标签）前实时将权重热切换至“未贴金池”，配合《灵质》与商店负片小丑将槽位扩至 6~9 槽，一局同时携带多张未贴金挂件过关。
2. **原版 `enhancement_gate` 增强牌刷池锁自动破除**：当未贴金名单中存在招财猫（需幸运牌）、钢铁小丑（需钢铁牌）、石头小丑（需石头牌）、黄金门票（需黄金牌）或玻璃小丑（需玻璃牌）时，脚本自动在商店/秘术包/标准包抓取魔术师、战车、高塔、恶魔、正义造牌，满足原版 `G.playing_cards` 至少 1 张对应增强牌的进池前提。
3. **阶段二（浮雕牌组金注 · 双倍标签狙击传奇）**：常规小丑清零、仅剩传奇小丑未贴金时，自动切换浮雕牌组积攒双倍标签，遇秘术/幻灵标签一次性连开 3~7 个超级包狙击《灵魂》（5/5 满槽开出《灵魂》时自动在包内卖掉非核心凑数牌接取传奇），并在第 150 张金贴落盘后自动补跑一局白注触发原版 `G.PROGRESS` 结算弹出 `Completionist++`。

---

## JSON-RPC 2.0 接口速查

也可以用任何语言（Python / Node.js / Go / curl）向 `http://127.0.0.1:12346/` 发送标准 JSON-RPC 2.0 POST 请求，或通过 `agent.py api <method> [json_params]` 单步调试：

```powershell
python ./scripts/agent.py api health
python ./scripts/agent.py api achievements
python ./scripts/agent.py api gamestate
python ./scripts/agent.py api weights "{\"preset\":\"completionist_plus_plus\"}"
python ./scripts/agent.py api speed "{\"fast\":false,\"mute\":false}"
```

| 方法名 | 适用阶段 | 功能说明 |
| --- | --- | --- |
| `health` / `gamestate` | 任意 | 健康检查 / 读取完整牌局、手牌、小丑词条、盲注、商店、卡包与牌库统计 |
| `achievements` | 任意 | 读取 31 项成就、未发现图鉴、20 挑战、15 牌组注度、150 金贴列表与推荐目标 |
| `weights` | 任意 | 实时读写 `JokerWeights` 指定小丑倍数或按成就预设一键热更新权重 |
| `speed` | 任意 | 动态切换 32x 极速/原版倍速与静音/正常音效 |
| `start` / `menu` | 任意 | 按指定 `deck` + `stake` 或 `challenge` 开新局、继续存档局，或返回主菜单 |
| `select` / `skip` | `BLIND_SELECT` | 选择当前盲注进入回合，或跳过小盲/大盲领取标签 |
| `play` / `discard` / `rearrange` | `SELECTING_HAND` | 按手牌下标出牌、弃牌，或重排手牌/小丑/消耗牌顺序 |
| `buy` / `reroll` / `next_round` | `SHOP` | 购买商店卡牌/礼券/补充包（支持满槽购入负片小丑）、刷新商店、进入下一盲注 |
| `sell` / `use` | `SELECTING_HAND` / `SHOP` / `SMODS_BOOSTER_OPENED` | 出售非永恒小丑/消耗牌（支持卡包打开状态腾位）、使用塔罗/星球/幻灵牌 |
| `pack` | `SMODS_BOOSTER_OPENED` | 在补充包内选牌（含指定手牌目标）或跳过补充包 |
| `cash_out` | `ROUND_EVAL` | 回合获胜后结算赏金进入商店 |
| `step` | 对局中 | 调用游戏内只读算分器执行一步战术动作（支持 `dry_run: true` 仅预览动作不执行） |
| `screenshot` | 非无头窗口模式 | 调用 Love2D `captureScreenshot` 导出当前画面 PNG |

---

## 从源码构建与测试

在本目录使用 **PowerShell 7 (`pwsh`)**（未安装独立 LuaJIT 时，脚本自动调用本地 Steam Balatro 目录下的 `lua51.dll` 执行测试，不启动游戏、不触碰玩家存档）：

```powershell
# 仅运行离线单元与模拟测试
pwsh ./scripts/build.ps1 -TestOnly

# 运行全部测试并打包生成 artifacts/BalatroBot-1.0.0-Public.zip
pwsh ./scripts/build.ps1
```

## 禁用与卸载

退出游戏后，在 Vortex 中禁用 `BalatroBot` 并重新部署，或直接删除 `%APPDATA%\Balatro\Mods\BalatroBot` 目录即可。卸载后原有的游戏存档、`settings.jkr` 音画设置与 `JokerWeights.txt` 均完整保留。详见 [随包说明与 MIT 许可声明](docs/BalatroBot.txt)。
