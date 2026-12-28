# iOS 原生采集模块（开发中）

本目录是独立的 iOS 原生模块，不属于 GitHub Pages 网页。网页版本继续保留在仓库根目录。

## 当前包含
- `BroadcastUpload/SampleHandler.swift`：ReplayKit Broadcast Upload Extension，按间隔采集视频帧、限制待处理帧数量，并原子写入 App Group。
- `Shared/XiangqiAppGroup.swift`：主 App 与扩展共用的 App Group 标识及文件名。
- `App/FrameInbox.swift`：主 App 前台轮询最新帧。
- `Recognition/BoardFrameAnalyzer.swift`：Vision 棋盘矩形定位与中文棋子 OCR 原型。它目前**不会输出可用于引擎的 FEN**，因为尚未可靠区分红黑棋子。
- `Recognition/XiangqiFEN.swift`：15类标签定义、未知/空位/棋子三态识别结果，以及严格的90格 FEN 构建器。

## FEN 构建规则
Core ML 分类模型的标签必须与训练数据目录完全一致：
`empty`, `red_r`, `red_n`, `red_b`, `red_a`, `red_k`, `red_c`, `red_p`, `black_r`, `black_n`, `black_b`, `black_a`, `black_k`, `black_c`, `black_p`。

调用 `XiangqiFENBuilder.cell(from:confidence:)` 时，低置信度或缺失结果会变成 `unknown`，不会被误当作空格。只有90个位置全部得到可信分类、且红帅和黑将各恰好一个时，才会生成 FEN。此检查是基础格式检查，不代替完整象棋规则合法性判断。

## 生成与构建
在 macOS 安装 Xcode 和 XcodeGen 后执行：

```bash
cd ios
xcodegen generate
open XiangqiAssistant.xcodeproj
```

仓库已添加 GitHub Actions macOS 模拟器构建工作流；每次提交 iOS 源码后可在 Actions 查看是否通过。模拟器构建通过不等于已在真机签名安装。

## Xcode 接入步骤
1. 打开生成的 XiangqiAssistant 工程。
2. 确认工程中存在 **Broadcast Upload Extension** target。
3. `XiangqiAppGroup.swift` 同时加入主 App 与 Broadcast Upload Extension。
4. `FrameInbox.swift`、`XiangqiMonitorView.swift`、`BoardFrameAnalyzer.swift`、`XiangqiFEN.swift` 加入主 App target。
5. `SampleHandler.swift` 只加入 Broadcast Upload Extension target。
6. 在主 App 和 Broadcast Upload Extension 的 Signing & Capabilities 中都添加 App Groups，并勾选同一个真实组 ID。
7. 把 `XiangqiAppGroup.identifier` 以及两个 entitlements 中的示例组 ID 改成你实际启用的 App Group ID。
8. 在 iPhone 上通过系统屏幕录制按钮长按并选择你的广播扩展，开始广播测试。

## 尚未完成
- 训练并加入真实的15类 Core ML `.mlmodel` 文件；当前仓库没有这个模型。
- 将 Core ML 输出接入 `XiangqiFENBuilder`，并用真实棋盘截图验证交叉点定位。
- 完成红黑棋子分类、棋盘透视校正、连续帧稳定性和行棋方判断。
- 接入真正的中国象棋引擎；不能用随机模拟着法替代。
- 补齐分析面板、棋盘预览、引擎输出展示和错误恢复。
- 将示例 Bundle ID、App Group ID 替换为实际签名配置。

## 重要边界
- ReplayKit 扩展负责采集并共享帧；主 App 通常只能在自己处于前台时轮询和显示结果。
- iOS 不允许普通 App 任意覆盖 JJ 象棋等其他 App 的界面。ReplayKit 不是跨 App 悬浮窗权限。
- 当前 OCR 是识别原型：棋盘边界、棋子字形、红黑颜色在不同平台主题、缩放和动画下可能误判。必须用真实截图建立测试集并加入置信度、连续帧校验与人工纠错。
- 本目录提供 Swift 源码和接入说明，不是已签名、已编译、可直接安装的 IPA。需要 macOS + Xcode 完成 target、签名和真机验证。
