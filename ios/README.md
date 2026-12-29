# iOS 原生采集模块（第一阶段）

本目录是独立的 iOS 原生模块，不属于 GitHub Pages 网页。网页版本继续保留在仓库根目录。

## 当前包含
- `BroadcastUpload/ SampleHandler.swift`：ReplayKit Broadcast Upload Extension，按间隔采集视频帧并原子写入 App Group。
- `Shared/ XiangqiAppGroup.swift`：主 App 与扩展共用的 App Group 标识及文件名。
- `App/ FrameInbox.swift`：主 App 前台轮询最新帧，避免重复读取同一文件。
- `Recognition/ BoardFrameAnalyzer.swift`：早期 OCR 原型。\n- `Recognition/`：15 类 Core ML 分类、棋盘四角检测、透视校正、90 个交叉点裁剪、连续帧稳定性与 FEN 构建；稳定判断会区分新局面与未变化局面，避免对同一局面反复启动引擎。\n- `Engine/ EngineManager.swift`：Pikafish UCI Swift 接口；未接入原生引擎时会明确报错，不会伪造分析结果。

## 生成与构建
XcodeGen 配置已将 `Recognition/` 和 `Engine/` 纳入主 App target。监控页现在会将最新广播帧交给 `BoardFrameRecognitionService`；同一稳定局面只触发一次引擎分析，后续未变化帧会跳过。行棋方暂由用户手动选择。识别模型 `PieceClassifier.mlmodel` 仍需训练并加入主 App target；Pikafish 原生 C++ bridge 与 NNUE 仍未提供。\n\n在 macOS 安装 Xcode 和 XcodeGen 后执行：

\`\`\`bash
cd ios
xcodegen generate
open XiangqiAssistant.xcodeproj
\`\`\`

仓库已添加 GitHub Actions macOS 模拟器构建工作流；每次提交 iOS 源码后可在 Actions 查看是否通过。模拟器构建通过不等于已在真机签名安装。

## Xcode 接入步骤
1. 打开生成的 XiangqiAssistant 工程。
2. File > New > Target，添加 **Broadcast Upload Extension**。
3. 将本目录 Swift 文件分别加入对应 target：
   - `XiangqiAppGroup.swift` 同时勾选主 App 与 Broadcast Upload Extension。
   - `FrameInbox.swift`、`BoardFrameAnalyzer.swift`、`Recognition/`、`Engine/` 只编译进主 App。
   - `SampleHandler.swift` 只勾选 Broadcast Upload Extension。
4. 在主 App 和 Broadcast Upload Extension 的 Signing & Capabilities 中都添加 App Groups，并勾选同一个组。
5. 把 `XiangqiAppGroup.identifier` 改成你实际启用的 App Group ID（两个 target 必须一致）。
6. 将 `FrameInbox` 接入主 App 前台界面；收到图像后调用 `BoardFrameAnalyzer.analyze(_:)`。
7. 在 iPhone 上通过系统屏幕录制按钮长按并选择你的广播扩展，开始广播测试。

## 重要边界
- ReplayKit 扩展负责采集并共享帧；主 App 通常只能在自己处于前台时轮询和显示结果。
- iOS 不允许普通 App 任意覆盖 JJ 象棋等其他 App 的界面。ReplayKit 不是跨 App 悬浮窗权限。
- 当前 OCR 是识别原型：棋盘边界、棋子字形、红黑颜色在不同平台主题/缩放/动画下可能误判。必须用真实截图建立测试集并加入置信度、连续帧校验与人工纠错。
- 本目录提供 Swift 源码和接入说明，不是已签名、已编译、可直接安装的 IPA/Xcode 工程。需要 macOS + Xcode 完成 target、签名和真机验证。
