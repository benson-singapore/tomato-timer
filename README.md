<div align="center">
  <img src="TomatoTimer/Assets.xcassets/AppIcon.appiconset/AppIcon-256.png" width="96" height="96" alt="番茄时钟应用图标">
  <h1>TomatoTimer · 番茄时钟</h1>
  <p><strong>一颗放在 Mac 桌面上的番茄，陪你专注，也提醒你休息。</strong></p>
  <p>专注记录保存在本机，无需账号。</p>
  <p>
    <img src="https://img.shields.io/badge/Platform-macOS%2014%2B-358556?style=flat&amp;logo=apple&amp;logoColor=white" alt="平台 macOS 14+">
    <img src="https://img.shields.io/badge/Language-Swift-B8442F?style=flat&amp;logo=swift&amp;logoColor=white" alt="语言 Swift">
    <img src="https://img.shields.io/badge/UI-SwiftUI%20%2B%20AppKit-286BC0?style=flat" alt="界面 SwiftUI 与 AppKit">
    <a href="https://github.com/benson-singapore/tomato-timer/releases/latest"><img src="https://img.shields.io/github/v/release/benson-singapore/tomato-timer?style=flat&amp;label=Release&amp;color=7446B5&amp;logo=github&amp;logoColor=white" alt="下载最新版本"></a>
  </p>
  <p><a href="#快速开始">快速开始</a> · <a href="#功能一览">功能一览</a> · <a href="#界面截图">界面截图</a> · <a href="#本地开发">本地开发</a></p>
  <img src="docs/screenshots/desktop-timer.png" width="880" alt="桌面番茄的两种状态：红色专注 18:42，绿色短休息 03:18">
  <p><sub>左侧为专注，右侧为短休息。表盘刻度显示本轮剩余进度。</sub></p>
</div>

## 快速开始

需要 **macOS 14（Sonoma）或更新版本**，以及带 macOS SDK 的完整 **Xcode**。取得源码后，在仓库根目录打开随附的 Xcode 工程：

```sh
open TomatoTimer.xcodeproj
```

1. 在 Xcode 中选择 **TomatoTimer** scheme 和 **My Mac**，按 **⌘R** 运行。
2. 回到普通桌面，把指针移到番茄上，点击「开始专注」。也可以通过菜单栏番茄图标或 Dock 右键菜单开始。
3. 首次开始计时时，macOS 可能询问是否允许通知。允许后即可收到专注和休息结束的提醒。

| 阶段 | 默认时长 | 何时进入 |
| --- | ---: | --- |
| 专注 | 25 分钟 | 开始使用，或结束休息后 |
| 短休息 | 5 分钟 | 完成一轮专注后，且尚未达到长休息间隔 |
| 长休息 | 15 分钟 | 每完成 4 轮专注后 |

默认在每轮结束时等待你确认。想连续运行，可以在「设置」中打开「自动开始下一轮」。各阶段时长和长休息间隔均可调整。

## 功能一览

| 入口 | 可以做什么 |
| --- | --- |
| **桌面番茄** | 拖动到顺手的位置，悬停操作计时。待机时点击数字可改时长。右键选择「添加标签…」可为本轮专注标记任务，也可调整置顶和不透明度（70%–100%）、跳过或重置本轮。 |
| **菜单栏与 Dock** | 菜单栏持续显示剩余时间。通过菜单栏或 Dock 右键菜单可开始、暂停、继续、跳过或重置，也可打开「专注中心」各页。 |
| **刘海计时** | 在具备实体刘海且有足够显示空间的屏幕上，计时信息显示在刘海两侧。右键桌面番茄可临时隐藏，手动开始或继续计时后恢复显示。可从菜单栏、Dock 或「设置」关闭。 |
| **到点提醒** | 每轮结束时，桌面番茄会反馈当前阶段已完成。授权后也可收到 macOS 通知，提示音可在应用设置中关闭。 |
| **专注中心** | 在同一个可调整大小的窗口查看专注统计、查询专注记录和修改设置。 |

桌面番茄留在普通桌面空间。切入其他应用的全屏空间时会隐藏，计时继续，切回原桌面即可看到它。右键选择「隐藏桌面番茄」可收起番茄，计时继续。可从顶部菜单或「设置 → 桌面番茄」重新显示，并在设置中调整大小。显示状态、大小、位置、置顶和不透明度会在下次启动时恢复。

### 专注统计与记录

- **专注统计**可按今天、本周、本月查看已完成番茄数、累计专注时间和分布图，也可查看任务标签汇总与连续专注天数。
- **专注记录**按完成时间倒序显示，支持今天、最近 7 天、最近 30 天和全部时间，可按任务标签搜索并分页浏览。
- 统计以每轮**完成时间**归入对应日期。完整结束的专注轮次才会保存，休息、主动跳过或重置的轮次不计入。
- 设置由 `UserDefaults` 保存在本机，专注记录由 `SwiftData` 保存在本机。应用无需账号，可离线使用。

### 提示音

在「设置 → 提醒」可分别选择专注结束和休息结束的声音并试听。音量可即时调节。到点默认连续响 3 次，可选 1–5 次或「持续」。选「持续」时可以设置最长响铃时间。响铃时可从桌面番茄、菜单栏或刘海停止提醒。提示音由应用播放，不受系统勿扰或专注模式影响。

应用自带闹铃、厨房计时器、柔和提示和鸟鸣。这四个声音均由项目脚本原创合成，按 CC0 1.0 提供。[查看音频来源与许可](TomatoTimer/Resources/Sounds/LICENSE.md)

## 界面截图

<p align="center">
  <img src="docs/screenshots/focus-center.png" width="780" alt="专注中心的设置页，左侧可切换专注统计、专注记录和设置">
</p>
<p align="center"><sub>专注中心 · 在一个窗口内切换统计、记录和设置</sub></p>

<p align="center">
  <img src="docs/screenshots/notch-timer.png" width="550" alt="实体刘海左侧显示剩余时间，右侧显示已暂停状态和继续按钮">
</p>
<p align="center"><sub>刘海计时 · 左侧查看剩余时间，右侧查看阶段并操作</sub></p>

## 本地开发

从仓库根目录运行：

```sh
# 编译 Debug 应用
xcodebuild -project TomatoTimer.xcodeproj -scheme TomatoTimer \
  -configuration Debug -derivedDataPath build/DerivedData build

# 运行编译好的应用
open build/DerivedData/Build/Products/Debug/TomatoTimer.app

# 运行 XCTest
xcodebuild -project TomatoTimer.xcodeproj -scheme TomatoTimer \
  -destination 'platform=macOS' -derivedDataPath build/DerivedData test
```

若终端的 `xcodebuild` 提示当前开发目录是 Command Line Tools，可以在当前终端指定完整 Xcode 的路径，再重试上述命令：

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
```

只有修改了 [`project.yml`](project.yml) 或需要重新生成工程时，才需要 XcodeGen。在仓库根目录运行 `xcodegen generate` 即可。

| 路径 | 职责 |
| --- | --- |
| [`TomatoTimer/Core/`](TomatoTimer/Core/) | 计时状态机、提醒、偏好设置与专注记录 |
| [`TomatoTimer/TimerUI/`](TomatoTimer/TimerUI/) | 桌面番茄、时长编辑和刘海提示 |
| [`TomatoTimer/Windows/`](TomatoTimer/Windows/) | 专注中心、统计、记录查询和设置 |
| [`TomatoTimerTests/`](TomatoTimerTests/) | 计时、统计、持久化和历史查询的 XCTest |

### 常见问题

- **开着应用却没看到桌面番茄？** 先退出其他应用的全屏空间，回到普通桌面。可以通过菜单栏继续操作计时。
- **没有收到到点提醒？** 在「设置 → 提醒」查看权限，或打开 macOS「系统设置 → 通知」允许番茄时钟通知，同时检查系统专注模式和应用内的提示音开关。
- **换了时长，当前倒计时没有变化？** 正在进行的计时保留启动时的时长。新设定在再次启动对应阶段时使用。
- **退出应用后还能继续这轮吗？** 重新打开会从待机开始。已经完成的专注记录与设置仍保存在本机。

## 反馈与贡献

反馈问题时，请附上 macOS 版本、复现步骤和预期结果。若涉及桌面悬浮窗或刘海计时，可补充显示器布局、是否处于全屏空间，以及能说明现象的截图。

## 许可证

本仓库的开源许可证待确定。
