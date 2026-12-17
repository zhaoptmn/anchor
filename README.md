<p align="center">
  <img src="Resources/AppIcon-Master.png" width="112" height="112" alt="锚点应用图标">
</p>

# 锚点 · Anchor

<p align="center">
  把计划、专注、记录和复盘放进同一天。<br>
  <sub>本地优先的 macOS 日程与生活记录应用 · 工程名 LocalDesk</sub>
</p>

锚点是一个本地优先的 macOS 应用，围绕「今天」把任务、专注、健身、饮食、娱乐和复盘串联起来。每天做了什么、专注了多久、身体状态如何、有哪些值得记住的事，都能在同一个地方回看。

数据只保存在这台 Mac 上。没有账号、没有云端，应用自身不发起网络请求。

[下载最新版](../../releases/latest) · [查看界面](#界面) · [从源码运行](#从源码运行)

## 下载

前往本仓库的 [Releases](../../releases/latest) 下载最新版本。

- 文件：`Anchor-1.0.0-macOS.zip`
- 系统：macOS 14 Sonoma 或更高
- 通用二进制：同时支持 Apple Silicon 与 Intel
- 下载后解压得到 `锚点.app`，拖入「应用程序」即可

> **首次打开提示**：当前发布包使用 ad-hoc 签名，未做 Apple Developer 公证。若 macOS 提示“无法验证开发者”，请在 Finder 中对 `锚点.app` 点右键 → 打开，再确认一次。

## 界面

| 首页总览 | 今日计划 |
| :---: | :---: |
| ![首页总览](Resources/Screenshots/home.png) | ![今日计划](Resources/Screenshots/today.png) |

| 专注计时 | 游戏娱乐沙漏 |
| :---: | :---: |
| ![专注计时](Resources/Screenshots/focus.png) | ![游戏娱乐沙漏](Resources/Screenshots/entertainment.png) |

| 健身计划 | 饮食计划 |
| :---: | :---: |
| ![健身计划](Resources/Screenshots/workout.png) | ![饮食计划](Resources/Screenshots/diet.png) |

| 每日复盘 | 数据与设置 |
| :---: | :---: |
| ![每日复盘](Resources/Screenshots/review.png) | ![数据与设置](Resources/Screenshots/data.png) |

## 怎么用

打开后，左侧有七个模块：

- **首页总览** — 接下来要做的任务、快速备忘和生活摘要一屏看清。
- **今日计划** — 点击右上角 `+` 新建任务，可设置日期、时段、重复、优先级、分类、子任务和备注。
- **健身计划** — 按日期安排训练；每个动作记录组数、重量和次数；可以保存训练模板，也能记录体重。
- **饮食计划** — 分别记录计划和实际餐食，支持份数、常用食物和饮水。
- **游戏娱乐** — 用沙漏管理今天的娱乐时间，支持开始/暂停、补记和到时提醒。
- **每日复盘** — 给当天打分并写下想法，历史复盘可以回看。
- **数据与设置** — 查看日 / 周 / 月回顾，备份与恢复，导出 CSV，切换外观。

一个日常顺序：

1. 早上先打开首页总览，再在今日计划里把今天要做的任务排好。
2. 做事时点任务的「开始专注」，或直接开一个番茄钟；娱乐时间用游戏娱乐里的沙漏管理。
3. 晚上到每日复盘写两句。第二天就能在首页和数据与设置里看到昨天的节奏。

## 从源码运行

环境要求：macOS 14+，Xcode 16+ 或 Swift 6+ 工具链；工程没有第三方依赖。

> 工程由 SwiftPM 管理，仓库没有 `.xcodeproj`。使用 Xcode 时直接打开 `Package.swift` 即可，选择 `LocalDesk` scheme 运行。

```bash
# 直接运行
swift run LocalDesk

# 构建可双击的 .app（生成 dist/锚点.app，并写入 Info.plist）
bash Scripts/build-app.sh release
open "dist/锚点.app"

# 运行测试
swift test
```

应用图标等资源在 `Resources/` 中；README 使用的截图在 `Resources/Screenshots/` 中。

## 数据与隐私

所有数据都保存在本机，应用不联网，没有账号或云同步。

默认数据目录：`~/Library/Application Support/LocalDesk/`

- `main.sqlite`：主数据库
- `backups/`：自动备份与手动备份
- `recovery/`：无法打开的旧数据库会移到这里，而不是被删除

在「数据与设置」中可以立即备份、从备份恢复和导出 CSV；恢复前会先保存当前数据的副本。开发或截图时可以用 `LOCALDESK_DATA_DIR` 指向临时目录，避免触碰真实数据。

## 项目结构

| 路径 | 说明 |
| --- | --- |
| `Sources/DayCore` | 日期、重复任务、汇总等纯逻辑 |
| `Sources/LocalStore` | SQLite 持久化与仓库 |
| `Sources/DeskApp` | SwiftUI 界面 |
| `Sources/LocalDesk` | 应用入口 |
| `Tests` | 单元测试与应用流程测试，共 197 项 |
| `Resources` | 应用图标与 README 截图 |
| `Scripts/build-app.sh` | 构建 `.app`，并生成 `Info.plist` |
