# 第三方项目与许可说明

本项目的在线版本使用 [engineXQ](https://github.com/kitsook/engineXQ) 提供的象棋 Web 应用源代码构建。

- 上游项目：engineXQ
- 上游仓库：https://github.com/kitsook/engineXQ
- 构建所用固定提交：`4c4cd74d5dff720476c57289fc97eebad34199be`
- 源代码许可：MIT，完整文本见本目录的 `LICENSE-engineXQ.txt`
- 当前部署配置启用内置 Wukong JavaScript 引擎。
- 当前构建不下载或分发 Pikafish / Fairy-Stockfish WASM 二进制或 NNUE 权重。若未来启用这些可选引擎，必须先单独核实并遵守各自代码与权重许可；尤其不能将带有非商业限制的权重用于商业服务。

本仓库中的 GitHub Actions 工作流会在构建时检出上述固定提交并构建 GitHub Pages。上游更新不会自动进入本项目，除非明确更新固定提交号并重新测试。
