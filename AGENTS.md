# myMod 开发指南

## 目录与范围

- 开始前阅读根目录、目标游戏和 Mod 的 README，检查工作区已有改动。每个 Mod 独立构建、测试和发布。保留用户改动，不顺带迁移其他项目。
- 使用 `games/<game-id>/<mod-id>/`，目录名用小写英文和连字符。源码、测试、脚本、文档和图片分别放入 `src/`、`tests/`、`scripts/`、`docs/`、`assets/`。仅将已在多个 Mod 中使用的逻辑上移共享。
- 使用简体中文写玩家说明。新增项目更新仓库和游戏索引。发布前使用本地构建链接，发布后再补真实的下载链接。

## 技术栈与构建

- 统一使用 PowerShell 7 的 `scripts/build.ps1` 作为入口。支持从任意工作目录调用，用 `$PSScriptRoot` 定位项目，提供 `-TestOnly`。需要游戏文件时支持 `-GameDir` 和游戏专用环境变量。缺少依赖要报出解决方法，测试失败立即停止。
- 优先复用同款游戏已有加载器和目标运行时。Unity IL2CPP 项目沿用 BepInEx 6、Harmony、C#、.NET 8 SDK，插件目标框架与游戏兼容。Balatro 沿用 Lovely、Lua 5.1/LuaJIT，兼容 Steamodded 共存。其他游戏先检查现有加载器。新增工具链要在 README 说明必要性。
- 用对应运行时测试规则和模拟场景。构建默认先跑测试，再用 .NET 压缩 API 生成 `artifacts/<ModName>-<版本>-Public.zip`，校验归档路径。构建与安装分离。
- 版本标签用 `<game-id>-<mod-id>-v<版本>`。不提交或打包游戏文件、加载器、存档、用户设置、机器路径、调试日志和构建缓存。不要将第三方扩展放入 Mod ZIP。

## Vortex 交付与验收

1. 每个对外分发的 Mod 都要支持 Vortex。先查对应游戏扩展的识别规则、部署目录和前置依赖。优先使用已有扩展，缺少扩展时明确记录缺口和适配方案。
2. 同一 ZIP 支持 Vortex 本地导入和手动解压。按扩展规则保留必要的目录层级，验证无重复外层目录、绝对路径、上级路径或散落到公共目录的文件。配置保存在可写位置，部署、升级和禁用时保留玩家设置。
3. 测试覆盖默认行为、启停、异常配置及关键游戏限制。涉及加载器共存时覆盖不同入口。变更打包结构或运行时挂接时，按授权在 Vortex 导入最终 ZIP、启用、部署，核对实际落点和加载日志，启动游戏验证主要功能。有条件时验证禁用再部署及恢复。
4. 保留用户已启用的其他 Mod 和存档。使用独立测试档或菜单验证，避免覆盖进行中的游戏。不要手改 Vortex 数据库、部署清单或在部署目录手动补文件来通过验收。
5. README 写清游戏版本、扩展和加载器版本、安装与升级步骤、入口、配置、禁用及卸载方法。交付时区分模拟测试、独立副本和真实 Vortex 验证，列出未测项与阻塞。未经授权不发布或推送。

## 发布与多平台同步

完整流程与工具调用细则见仓库级 Skill [`.agents/skills/mod-release/SKILL.md`](.agents/skills/mod-release/SKILL.md)。

1. **路径隐私与提交隔离**：严禁在源码、脚本、测试、文档或 Skill 中暴露本机目录（含操作系统用户名、个人工作区路径、特定机器的盘符与 Steam 库路径）或任何 API Key / Token。脚本必须通过 `$PSScriptRoot`、仓库相对路径、环境变量（如 `BALATRO_DIR`）或系统注册表动态定位外部依赖；文档示例统一使用 `%APPDATA%`、`~` 或 `<GameDir>` 占位符。多项目并行时仅暂存目标 Mod 关联改动，不顺带提交其他在研项目。
2. **Git 标签与 GitHub Release**：经用户授权发布时，先执行目标 Mod 的 `pwsh ./scripts/build.ps1` 完成测试与 Vortex 归档结构校验，确认生成 `artifacts/<ModName>-<版本>-Public.zip`，再按 `<game-id>-<mod-id>-v<版本>` 推送标签并创建包含该 ZIP 附件的 GitHub Release。
3. **NexusMods 官方 v3 API 免浏览器发布**：
   - 统一优先使用 `nexusmods-publisher` MCP 工具或仓库脚本 `.agents/skills/mod-release/scripts/nexus_release.py`（通过环境变量 `NEXUSMODS_API_KEY` 或用户主目录下的本地凭据文件鉴权，严禁将凭据写入仓库），直接调用 `https://api.nexusmods.com/v3`。
   - **更新已有 Mod**：全程零浏览器交互——通过 v3 分片上传接口直传 `*-Public.zip`，自动创建新版本、开启 Mod Manager（Vortex）下载、同步主版本号、归档旧版本，并通过 API 同步中英双语 BBCode 页面说明与 Changelog。
   - **首次上架全新 Mod（0 → 1）**：因官方 API 未提供新建空白页面接口（`POST /mods`）且网页新建受 Cloudflare Turnstile 保护，严禁尝试绕过人机验证；仅首次由人工在网页端建立最简空草稿拿到 `mod_id`，随后立即切回 v3 API 直传 `.zip` 主文件与完整双语 BBCode 文档，最后在网页补传至少 1 张 `16:9` 展示缩略图、确认权限声明并点击 `Publish mod` 公开。
4. **下载链接回填**：确认 GitHub Release 或 NexusMods 页面状态变为已公开（`published`）后，再将真实下载链接回填至根目录、游戏级和 Mod 的 `README.md`。
