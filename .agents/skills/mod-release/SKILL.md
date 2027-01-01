---
name: mod-release
description: >-
  myMod 仓库专用的 Mod 打包验收、隐私路径审计、GitHub Release 与 NexusMods v3 Upload API 免浏览器发布流程。
  当用户要求推送、发布、更新仓库内任意游戏 Mod 版本，或上传安装包与更新日志到 NexusMods / GitHub Releases 时激活本技能。
---

# myMod 发布与 NexusMods / GitHub 同步技能

本技能用于将 `games/<game-id>/<mod-id>/` 下的 Mod 安全、免浏览器地构建并发布至 **GitHub Releases** 与 **NexusMods（官方 v3 Upload API）**。未经用户明确授权不得执行 `git push` 或对外发布。

## 1. 发布前检查：构建验收与隐私审计

1. **独立构建与测试**：在目标 Mod 目录运行 PowerShell 7 构建入口：
   ```powershell
   pwsh ./scripts/build.ps1
   ```
   确认全部单元/模拟测试通过，且生成的 `artifacts/<ModName>-<Version>-Public.zip` 通过 Vortex 目录层级校验（不包含加载器 DLL、游戏本体或上级路径）。
2. **本机目录与敏感信息扫描（必做）**：
   - 检查待暂存文件（`git diff` / 新增文件），确保**零本机绝对路径泄露**（不得出现本机操作系统用户名、本地工作区盘符路径、硬编码的本机 Steam 目录等；脚本内统一用 `$PSScriptRoot`、环境变量或注册表自动探测，文档统一用 `%APPDATA%`、`~` 或 `<GameDir>`）。
   - 确保不含任何 API Key、Token、`artifacts/`、`__pycache__/`、`*.pyc`、`*.dll`、`*.zip`。
3. **暂存隔离**：
   - 运行 `git status` 检查工作区；若根目录 `README.md` 或其他 `games/` 子目录存在未发布的并行在研项目改动，**仅暂存当前发布 Mod 的关联文件与对应索引行**，保留用户其他在研改动不动。

## 2. 凭据与工具选择（严禁写入仓库）

优先调用全局 `nexusmods-publisher` MCP 工具（如 `nexusmods-publisher_api`）；若当前环境未挂载该 MCP，则直接调用本技能配套的零依赖脚本 [nexus_release.py](./scripts/nexus_release.py)：

```powershell
python ./.agents/skills/mod-release/scripts/nexus_release.py --cli configure_credentials
```

- **凭据读取顺序**（仅保存在系统环境变量或用户主目录 `~` 下，绝不存入仓库）：
  1. 环境变量：`NEXUSMODS_API_KEY`（或 `NEXUS_API_KEY`）、`GITHUB_TOKEN`（或 `GH_TOKEN`）
  2. 用户主目录凭据文件：`~/.config/mymod/credentials.json` 或 `~/.gemini/antigravity/plugin_data/nexusmods-publisher/credentials.json`
- 若尚未配置：提示用户在 `https://next.nexusmods.com/settings/api-keys` 生成 **Personal API Key**（以及可选在 `https://github.com/settings/tokens` 生成带仓库 `Contents: Read and write` 权限的 Token），通过 `configure_credentials` 保存至用户主目录。

## 3. NexusMods 官方 v3 API 发布规范

NexusMods 官方 v3 接口（`https://api.nexusmods.com/v3`，使用 `apikey` 请求头）支持免浏览器、免 Cloudflare 验证完成所有文件上传、版本更新与文档同步。

### 模式 A：更新已有 Mod（全程 100% API 零浏览器）

1. 调用 `nexus_list_my_mods` 或 `nexus_get_mod`（可传入 `mod_url` 或 `game_domain` + `game_scoped_id`）获取全局 `mod_id` 及当前激活主文件的 `file_id`。
2. 如说明文档有更新，调用 `nexus_edit_mod`（`PATCH /v3/mods/{id}`）同步简短 `summary` 与中英双语 BBCode `description`。
3. 调用 `nexus_publish_file` 上传 `artifacts/<ModName>-<Version>-Public.zip`：
   - **参数约束**（v3 API 强校验）：
     - `display_name`：最长 50 字符，仅允许字母、数字、空格及 `_'().-`（例如 `BalatroBot 1.0.0 Public`）；
     - `version`：匹配 `^[a-zA-Z0-9.-]+$`（例如 `1.0.0`）；
     - `description`（文件槽简注）：最长 **255 字符**；
     - `category`：主安装包设为 `"main"`，并保持 `primary_mod_manager_download: true`、`allow_mod_manager_download: true`、`update_mod_version: true`、`archive_existing_file: true`；
     - `changelog`：传入本次版本的更新要点（自动写入 `POST /v3/mods/{id}/changelogs`）。

### 模式 B：首次上架全新 Mod（0 → 1 混合流程）

NexusMods 官方所有 API（v1 / v2 GraphQL / v3）均未开放 `POST /mods`（新建空白页面），且网页新建接口受 Cloudflare Turnstile 真人验证保护。**严禁使用任何手段绕过或破解 Cloudflare 人机验证**：

1. 先调 `nexus_list_my_mods` 检查账号下是否已有该 Mod 的未发布草稿（`status: "not_published"`）。
2. 若尚无草稿，提供预填好的 **Game / Category / Mod Name / Short description（≤350 字符）** 四项文本，请用户在正常浏览器打开 `https://www.nexusmods.com/?uploadMod=true` 点击一次 **`Create draft`** 建立空草稿壳（无需在网页传 `.zip` 或填长篇介绍）。
3. 草稿一建立，立即通过 `nexus_list_my_mods` 自动识别新草稿的 `mod_id` 与 `game_scoped_id`（即公开 URL 中的数字编号）：
   - 调用 `nexus_edit_mod` 写入完整中英双语 BBCode 描述；
   - 调用 `nexus_publish_file` 通过 v3 S3 分片接口直传首个主文件（自动走 `POST /v3/mod-files` 创建首个文件槽位）并写入 Changelog。
4. 提醒用户在草稿 `Media` 页上传至少 1 张 `16:9` 展示缩略图、确认 `Permissions` / AI 辅助声明后点击 **`Publish mod`**，随后用 `nexus_list_my_mods` 验证状态变为 `"published"`。

## 4. Git 标签、GitHub Release 与链接回填

1. 版本标签严格遵循 `<game-id>-<mod-id>-v<版本>`（例如 `balatro-balatrobot-v1.0.0`、`path-of-idle-pilgrim-forge-v1.2.0`）。
2. 若已配置 `GITHUB_TOKEN`（或安装了已登录的 `gh` CLI），调用 `github_publish_release`（或 `gh release create`）针对该标签创建 GitHub Release 并挂载 `artifacts/<ModName>-<Version>-Public.zip`。
3. 确认 NexusMods 页面（`status == "published"`）与/或 GitHub Release 已正式公开后，将真实下载链接回填至：
   - 仓库根 `README.md`
   - 游戏目录 `games/<game-id>/README.md`
   - 模组目录 `games/<game-id>/<mod-id>/README.md`
   核对 `git diff --cached` 无误后提交并推送。
