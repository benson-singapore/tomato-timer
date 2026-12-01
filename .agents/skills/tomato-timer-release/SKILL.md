---
name: tomato-timer-release
description: TomatoTimer 的发布编排。当用户说"打包""构建安装包""发布新版""出 DMG""发到 GitHub Releases"时使用：先确认版本号，调用 release-notes 写更新日志，同步版本、提交并打 tag，由 GitHub Actions 构建 ad-hoc 签名的 Apple Silicon DMG 并发布到 GitHub Release，最后监控和核对结果。
---

# tomato-timer-release

编排 skill：决定何时发、怎么发、发完怎么验证。更新日志的内容交给 `release-notes`。

仓库：`benson-singapore/tomato-timer`，默认分支 `main`，远程 `origin`。Tag 和 Release 名为 `vX.Y.Z`。

## Step 0：先确认版本（硬性规则）

改文件、commit、tag、push 之前，必须先问用户：

1. 读当前版本：`project.yml` 里的 `MARKETING_VERSION`。
2. 读最新 tag：`git tag --sort=-v:refname | head -n 1`（可能没有）。
3. 让用户二选一：
   - **新版本 X.Y.Z**：由用户指定。可以建议当前版本 +0.0.1，只作提示，**禁止静默自增**。
   - **重建已有版本**：把已发布的 tag 移到新 commit 并替换 Release 资产。这会改动已公开的内容，必须单独得到用户明确确认。
4. 检查 `git status --short`。有与发布无关的未提交改动时，先请用户提交或暂存，不要替用户处理。
5. 检查当前分支是 `main`，且 `git fetch origin && git status -sb` 显示与 `origin/main` 没有分叉。

## Step 1：版本契约

以下位置必须同为 `X.Y.Z`：

| 文件 | 字段 |
| --- | --- |
| `project.yml` | `targets.TomatoTimer.settings.base.MARKETING_VERSION` |
| `TomatoTimer.xcodeproj/project.pbxproj` | 所有 `MARKETING_VERSION = …;`（由 xcodegen 生成） |

做法：只改 `project.yml`，再运行 `xcodegen generate` 重新生成工程，然后用 `grep -n MARKETING_VERSION TomatoTimer.xcodeproj/project.pbxproj` 确认全部是新版本。`CURRENT_PROJECT_VERSION`（构建号）每次发布加 1，同样只改 `project.yml`。

## Step 2：确保发布工作流存在

`.github/workflows/release.yml` 不存在，或与模板不同而用户没有改过时：

```bash
mkdir -p .github/workflows
cp .agents/skills/tomato-timer-release/assets/release.yml .github/workflows/release.yml
```

工作流要点：tag `v*` 触发；`macos-15` runner，选用最新稳定版 Xcode；检查 tag 与 `MARKETING_VERSION` 一致；运行 `scripts/build-dmg.sh` 构建并 ad-hoc 签名；校验签名；以 `docs/update/<tag>.md` 为正文创建或更新 Release，上传 DMG。鉴权用 `github.token`，**不要**配置 `GH_TOKEN` secret。

本地可先运行 `scripts/build-dmg.sh X.Y.Z` 确认能出包（产物在 `dist/`，已被 git 忽略）。

## Step 3：先写更新日志（release-note-first）

读 `.agents/skills/release-notes/SKILL.md`，然后：

```bash
.agents/skills/release-notes/scripts/git-release-context.sh \
  --target-tag "vX.Y.Z" \
  --from-tag "$(git tag --sort=-v:refname | head -n 1)"
```

- 没有任何 tag 时按首发处理：`--from-tag ""`，范围是 HEAD 的全部历史，并在日志中说明。
- 按 release-notes 的规范写 `docs/update/vX.Y.Z.md`（中文）。
- 在 Actions 成功前，日志里不得写"构建已通过"。

## Step 4：提交与推送

一次 commit 包含版本号、更新日志，以及新增或更新的工作流：

```bash
git add project.yml TomatoTimer.xcodeproj docs/update/vX.Y.Z.md .github/workflows/release.yml
git commit -m "chore(release): vX.Y.Z"
git push origin main
git tag vX.Y.Z
git push origin vX.Y.Z
```

推送 tag 就是触发点。推送前向用户说明将推送的 commit 和 tag。

## Step 5：监控与验证

```bash
gh run list --workflow release.yml --limit 3
gh run watch <run-id> --exit-status
```

run 结束后才能宣称成功，并逐项核对：

- [ ] 该 tag 的工作流 run 成功
- [ ] GitHub Release `vX.Y.Z` 存在，不是 draft（除非用户要求）
- [ ] Release 正文与 `docs/update/vX.Y.Z.md` 一致：`gh release view vX.Y.Z --json body,isDraft,assets`
- [ ] Release 资产里有文件名含 `aarch64` 的 `.dmg`
- [ ] 本地 `main` 与 `origin/main` 同步

向用户报告 Release 链接和 DMG 文件名。

## 失败处理

- `gh run view <run-id> --log-failed` 查原因，修复后发**新版本号**。
- 只有用户明确确认后才能重建同一版本：`git push origin :refs/tags/vX.Y.Z`，在新 commit 上重新打 tag 并推送。工作流对已存在的 Release 会更新正文并覆盖资产。
- 用户反馈"应用已损坏"时，先查该版本的 `Verify ad-hoc signature` 步骤，不要让用户关闭 Gatekeeper。

## 签名与首次打开

项目没有 Apple 开发者账号，使用 ad-hoc 签名（`CODE_SIGN_IDENTITY=-`），不能通过 Apple 公证。更新日志的"首次打开"章节必须写明：右键 → 打开，或 `xattr -dr com.apple.quarantine /Applications/TomatoTimer.app`。
