---
name: release-notes
description: 检查或生成基于 Git tag 的版本更新日志（docs/update/vX.Y.Z.md）。当用户说"检查更新日志""添加/更新更新日志""写个版本日志""生成 release note"，或发布流程需要先写更新日志时使用。内容只来自 Git 取证脚本，不编造。
---

# release-notes

通用 skill：从 Git tag 和 commit 历史收集证据，检查或生成 `docs/update/<tag>.md`。

## 取证脚本（只读）

`.agents/skills/release-notes/scripts/git-release-context.sh` 输出 `KEY=value` 证据，不写任何文件。

```bash
# 已存在的 tag（不传 --tag 时取版本号最大的 tag）
.agents/skills/release-notes/scripts/git-release-context.sh --tag v0.2.0

# 计划发布、还没打 tag：以最新 tag 为起点、HEAD 为终点
.agents/skills/release-notes/scripts/git-release-context.sh \
  --target-tag v0.2.0 \
  --from-tag "$(git tag --sort=-v:refname | head -n 1)"
```

| 字段 | 说明 |
| --- | --- |
| `TAG` / `TAG_COMMIT` / `TAG_DATE` / `TAG_SUBJECT` | 目标 tag（计划发布时为 HEAD）信息 |
| `PLANNED` | `true` 表示 tag 还未创建 |
| `PREVIOUS_TAG` / `RANGE` | 上一个 tag 与 commit 范围 |
| `INITIAL_RELEASE` | 首发为 `true`，范围是目标可达的全部历史 |
| `[COMMITS]` | `%h %aI %s` 格式的 commit 列表（不含 merge） |
| `[STAT]` | `git diff --stat` 变更统计 |

## Check 模式（只审计，不改文件）

1. 运行 `git tag --sort=-v:refname` 和 `ls docs/update/`。
2. 报告：每个 tag 是否有同名笔记；文件名是否精确等于 tag 名；最新 tag 是否缺笔记；有没有笔记对应不到 tag。
3. 询问用户是否补齐。**未经确认不写文件。**

## Generate 模式

1. 运行取证脚本，拿到范围内的 commit 和统计。
2. 写 `docs/update/<tag>.md`，文件名必须精确等于 tag 名（如 `docs/update/v0.1.0.md`）。
3. 默认中文，必含章节，按此顺序：

```markdown
# TomatoTimer vX.Y.Z

## 版本
## 发布时间
## 概述
## 新功能 / 变更
## 修复
## 构建 / 发布说明
## 首次打开
## 来源范围
```

分类规则：
- `feat(scope):` → 新功能 / 变更；`fix(scope):` → 修复。
- `docs` / `chore` / `refactor` / `test` / `ci` / `build` → 合并进"新功能 / 变更"末尾的"其他"小节，或在没有用户可见影响时只在来源范围中列出。
- 不符合约定的 commit 按其实际内容归类；看不出来时放进"其他"。
- 某个章节没有内容时写"无"，不要删掉章节。

写作规则：
- 用用户能看懂的话描述变化，一条一个变化；不要照抄 commit 标题。
- **不得编造**历史中没有的功能、修复或测试结果。
- 发布时间：计划发布写"待发布（以 GitHub Release 时间为准）"；已打 tag 写 `TAG_DATE` 的日期。
- 构建 / 发布说明：写流水线的**预期产出**（macOS Apple Silicon DMG，ad-hoc 签名）。在 Actions 成功前，不得写"构建已通过"。
- 首次打开（ad-hoc 签名，未经 Apple 公证）：
  1. 把 `TomatoTimer.app` 拖到"应用程序"；
  2. 在"应用程序"里右键 `TomatoTimer` → **打开** → 再点一次"打开"；
  3. 或执行 `xattr -dr com.apple.quarantine /Applications/TomatoTimer.app`。
- 来源范围：写 `RANGE`，并列出每个 commit 的短 hash 和标题，保证可审计。首发时注明"首个版本，包含全部历史"。
