# Pilgrim Forge

![Pilgrim Forge 的流派配装、推荐天赋和开箱入库](assets/PilgrimForge-Header.png)

[游戏索引](../) · [下载 v1.2.0](https://github.com/leonGravel/myMod/releases/download/path-of-idle-pilgrim-forge-v1.2.0/PilgrimForge-1.2.0-Public.zip) · [版本说明](https://github.com/leonGravel/myMod/releases/tag/path-of-idle-pilgrim-forge-v1.2.0) · [中英文随包说明](docs/PilgrimForge.txt)

《放置之路：古神复苏》简体中文界面插件。适用于 Windows x64，已测试 Steam Build 27284784 和 BepInEx 6 IL2CPP be.793。

## 安装

先备份存档，完成[游戏环境准备](../#本地准备)，关闭游戏并停用旧版。下载上方 ZIP 安装包，选择一种方式。

- **Vortex** 已有兼容游戏扩展时，将 ZIP 拖入 Mods，启用并部署。
- **手动安装** 将 ZIP 中的 `BepInEx` 目录合并到 `PathOfIdle.exe` 所在目录。

确认插件位于 `BepInEx/plugins/PilgrimForge/PilgrimForge.dll`。卸载时先关闭游戏，再在 Vortex 中禁用并重新部署，或移除手动安装的 DLL。卸载不会撤销已经消耗的资源或变更的装备。

## 使用

| 入口 | 操作 | 注意事项 |
| --- | --- | --- |
| 流派推荐 → 装备图标 | 查看已穿戴、背包、仓库、珍藏或未拥有状态。点击绿色标记换上单件，也可穿戴整套 | 不取其他角色身上的装备。从仓库或珍藏取出时请留一个背包空格 |
| 流派推荐 → 应用推荐天赋 | 预览点数分配后确认 | 根据游戏的技能和专精列表计算点数。需要重置时会消耗预览列出的血液，未解锁项目会跳过 |
| 关闭仓库 → 角色背包 → 开箱入库 | 开 1、10、100 个或整组，随时可停止后续开箱 | 背包和基础仓库各需一个空格。原有自动出售规则继续生效，仅转存本次保留的装备 |

右键开箱自动转存默认开启，可在开箱面板中切换，仅本次运行有效。面板批量入库已实测并重启核对。右键实测只覆盖了被过滤的掉落，右键保留装备的转存已通过模拟测试。

## 从源码构建

在本目录使用 PowerShell 7 和 .NET 8 SDK。完整编译还需要 .NET 6 引用包及本机游戏生成的 BepInEx 互操作程序集。运行测试无需游戏文件。

```powershell
# 仅运行规则测试和模拟场景测试
./scripts/build.ps1 -TestOnly

# 选择实际游戏目录，运行全部测试、编译并打包
./scripts/build.ps1 -GameDir 'D:\SteamLibrary\steamapps\common\PathOfIdle'
```

也可以设置环境变量 `PATH_OF_IDLE_DIR` 后直接运行 `./scripts/build.ps1`。输出在 `artifacts/`，脚本不会自动安装或修改游戏存档。

| 模块 | 职责 |
| --- | --- |
| `Entry.cs`、`Widgets.cs` | 页面生命周期、原生风格控件和确认弹窗 |
| `Rules.cs`、`Inventory.cs` | 匹配推荐装备、切换装备、核验物品移动 |
| `Talents.cs` | 天赋预览、资源校验、重置和分点 |
| `BoxMenu.cs`、`Unpack.cs`、`BoxWatch.cs` | 批量开箱、过滤统计、右键奖励追踪和入库核验 |

插件代码与发布资料使用 OpenAI Codex 辅助开发。
