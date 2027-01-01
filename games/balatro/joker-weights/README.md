# Joker Weights · 小丑权重

在 **收藏 → 小丑** 中点击想多见到的牌。每张牌单独设置，改动从下一次生成商店牌或小丑包内容开始生效。

## 安装

先退出游戏并备份存档。两种方式选一种。升级时先禁用旧包并重新部署，或将手动安装的旧目录移出 Mods。1.0.0 使用的 `lovely.toml` 与新版的 `lovely/weights.toml` 同时保留会导致重复加载。

### Vortex / NexusMods 安装

1. 在 Games 中添加 Balatro，安装 [Balatro Vortex Extension](https://www.nexusmods.com/site/mods/1315) 并按提示重启。扩展会尝试安装 Lovely 和 Steamodded。本模组只依赖 Lovely。
2. 前往 [NexusMods · Joker Weights (#1074)](https://www.nexusmods.com/balatro/mods/1074)，点击 **Mod Manager Download（Vortex）** 一键安装，或下载 `JokerWeights-1.0.2-Public.zip` 后在 Balatro 的 Mods 页选择 **Install From File** 导入、启用并部署。保持原始 ZIP 结构，扩展可通过 Lua 文件或 `lovely/` 目录识别模组。
3. 检查游戏目录中有 `winmm.dll`，在 `%APPDATA%\Balatro\Mods\` 下找到同一个模组目录内的 `JokerWeights.lua` 与 `lovely\weights.toml`。启动游戏，打开收藏中的小丑页，翻页按钮旁应显示“加权已开”。这是 Lovely 模组，无需在 Steamodded 列表中单独启用。

### 手动安装

从 [Lovely 0.10.0 官方发布页](https://github.com/ethangreen-dev/lovely-injector/releases/tag/v0.10.0) 下载 Windows x64 版，将 `winmm.dll` 放在 `Balatro.exe` 旁。把 ZIP 中的 `JokerWeights` 文件夹解压到 `%APPDATA%\Balatro\Mods\`。没有 Mods 目录就新建。

## 调整权重

1.0.2 修复与 Steamodded 共用时左上角权重不显示的问题。升级后重启游戏即可，已有权重设置会保留。

- 初始所有牌都是 1 倍。点击已解锁的非传奇小丑，按 **1 → 2 → 5 → 10 → 20 → 50 → 1** 循环。左上角没有数字即为 1 倍。
- 可以同时设置多张牌。点击蓝色按钮暂停或恢复所有加权。暂停后角标变灰，原有设置保留。
- 配置自动保存在 `%APPDATA%\Balatro\JokerWeights.txt`，多个档案共用。退出游戏再删除此文件即可全部重置。

### 概率怎么算

游戏先决定牌的类型和稀有度，再从这个稀有度中符合条件的小丑里抽取。某张牌此时的抽中概率等于它的权重除以所有候选牌的权重之和。

例如抽到稀有小丑时，有 20 张符合条件，只有蓝图设置了 5 倍。蓝图在这次抽取中的概率就从 1/20（5%）变为 5/24（约 20.8%）。稀有小丑本身出现的概率保持不变。

只影响普通商店上架、刷新和小丑包。保留游戏的解锁、禁牌、重复限制及特殊出场条件。标签指定的牌、审判、灵魂和其他生成来源保持原样。相同种子的出牌结果可能变化。其他改写商店或卡池的模组未做兼容测试。

## 卸载

退出游戏。在 Vortex 中禁用并重新部署，或移除手动安装的 `Mods\JokerWeights`。配置可保留。若还有其他模组使用 Lovely，请保留加载器。

## 构建和测试

在本目录使用 PowerShell 7。脚本优先调用 LuaJIT 或 Lua 5.1。没有独立解释器时，用 `-GameDir` 或环境变量 `BALATRO_DIR` 指向含 `lua51.dll` 的游戏目录。构建不启动游戏。

```powershell
./scripts/build.ps1 -TestOnly -GameDir 'D:\SteamLibrary\steamapps\common\Balatro'
./scripts/build.ps1 -GameDir 'D:\SteamLibrary\steamapps\common\Balatro'
```

构建会运行测试并校验 ZIP 内文件路径，安装包输出至 `artifacts/`。

已在独立的 Windows Steam 版 1.0.1o-FULL（Build 17459173）副本和 Lovely 0.10.0 下验证收藏页点击、翻页、配置、开关及商店和小丑包的候选池。
