# 小丑牌 · Balatro

[Steam 2379780](https://store.steampowered.com/app/2379780/) · [返回合集](../../)

| Mod | 说明 | 下载与发布页 | 已测试环境 |
| --- | --- | --- | --- |
| [Joker Weights](joker-weights/) | 在收藏页点击调整指定小丑在商店与小丑包中的抽取权重（1x ~ 50x） | [NexusMods #1074](https://www.nexusmods.com/balatro/mods/1074) | Windows x64 · 1.0.1o-FULL · Lovely 0.10.0 · 兼容 Steamodded 26.1002.0 |
| [BalatroBot](balatrobot/) | 基于 coder/balatrobot 的无屏 JSON-RPC 2.0 接口、联动 Joker Weights、通用全成就 Agent 与两阶段 150/150 全金贴工厂 | [NexusMods #1075](https://www.nexusmods.com/balatro/mods/1075) | Windows x64 · 1.0.1o-FULL · Lovely 0.10.0 · Steamodded 26.1002.0 |

## Vortex / NexusMods 一键安装

1. 在 Vortex 的 Games 中添加 Balatro，安装 [Balatro Vortex Extension](https://www.nexusmods.com/site/mods/1315)（1.1.2 已测）并按提示重启。该扩展会自动配置 Lovely（部署到游戏根目录 `winmm.dll`）与 Steamodded（部署到 `%APPDATA%\Balatro\Mods\`）。
2. 打开 NexusMods 页面（[Joker Weights](https://www.nexusmods.com/balatro/mods/1074) 与 [BalatroBot](https://www.nexusmods.com/balatro/mods/1075)），可直接点击页面右上角 **Vortex（Mod Manager Download）** 一键拉起 Vortex 安装，或下载手动压缩包后通过 Vortex **Install From File** 导入、启用并部署，避免混用手动副本。

## 手动安装加载器与模组

1. 退出游戏，从 [Lovely 0.10.0 官方发布页](https://github.com/ethangreen-dev/lovely-injector/releases/tag/v0.10.0) 下载 Windows x64 压缩包，将 `winmm.dll` 放到 `Balatro.exe` 旁。
2. 使用 `BalatroBot` 时需同时安装 [Steamodded 26.1002.0](https://github.com/Steamodded/smods/releases) 至 `%APPDATA%\Balatro\Mods\`（仅使用 `Joker Weights` 时无需安装 Steamodded）。
3. 将对应模组 ZIP 中的 `JokerWeights` 或 `BalatroBot` 文件夹解压至 `%APPDATA%\Balatro\Mods\` 下即可。游戏本体、加载器及玩家存档不随模组分发。
