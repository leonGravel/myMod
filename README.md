# myMod

按游戏整理的 Mod 合集。每个 Mod 独立构建和发布，玩家只需下载对应的安装包。

| 游戏 | Mod | 功能 | 下载 |
| --- | --- | --- | --- |
| [放置之路：古神复苏](games/path-of-idle/) | [Pilgrim Forge](games/path-of-idle/pilgrim-forge/) | 流派配装、推荐天赋、开箱入库 | [v1.2.0 · ZIP](https://github.com/leonGravel/myMod/releases/download/path-of-idle-pilgrim-forge-v1.2.0/PilgrimForge-1.2.0-Public.zip) |
| [小丑牌](games/balatro/) | [Joker Weights](games/balatro/joker-weights/) | 在收藏里给指定小丑增加商店和小丑包抽取权重 | [v1.0.2 · NexusMods](https://www.nexusmods.com/balatro/mods/1074) |
| [小丑牌](games/balatro/) | [BalatroBot](games/balatro/balatrobot/) | 基于 coder/balatrobot 的无屏 JSON-RPC 接口、JokerWeights 联动与全成就/全金贴 Agent | [v1.0.0 · NexusMods](https://www.nexusmods.com/balatro/mods/1075) |

[所有版本与更新记录](https://github.com/leonGravel/myMod/releases)

## 如何添加游戏和 Mod

每款游戏在 `games/` 下使用独立目录。同一款游戏的多个 Mod 放在同级目录，按需使用以下结构。

```text
games/
└── <game-id>/
    ├── README.md           游戏版本、通用依赖和 Mod 索引
    └── <mod-id>/
        ├── README.md       安装、使用、构建与卸载
        ├── src/            插件源码
        ├── tests/          测试与模拟数据
        ├── scripts/        本 Mod 的构建和打包脚本
        ├── docs/           随包文档
        └── assets/         展示图与横幅
```

目录名采用小写英文和连字符，例如 `games/path-of-idle/pilgrim-forge/`。新增项目时更新游戏索引和本页。只有真正需要跨 Mod 复用的代码才移到游戏级目录。

版本标签使用 `<game-id>-<mod-id>-v<版本号>`，避免不同游戏或 Mod 之间的版本冲突。安装包随对应的 GitHub Release 发布。游戏本体、加载器、存档、构建缓存和本地路径配置不纳入版本控制。