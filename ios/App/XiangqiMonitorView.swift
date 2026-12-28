import SwiftUI
import CoreImage

struct XiangqiMonitorView: View {
    @StateObject private var inbox = FrameInbox()
    @State private var recognitionText = "等待屏幕广播画面…"
    @State private var engineText = "等待棋盘识别结果"
    @State private var sideToMove = "w"
    @State private var isAnalyzing = false
    @State private var showCalibration = false
    @State private var boardCalibration: BoardCalibration?

    private let recognizer = BoardFrameRecognitionService()

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {
                    Group {
                        if let image = inbox.latestImage {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 360)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        } else {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.secondary.opacity(0.12))
                                .frame(height: 220)
                                .overlay(
                                    Text("启动系统屏幕广播后，这里会显示最新画面")
                                        .multilineTextAlignment(.center)
                                        .padding()
                                )
                        }
                    }

                    HStack(spacing: 10) {
                        Button {
                            showCalibration = true
                        } label: {
                            Label(boardCalibration == nil ? "手动校准棋盘" : "重新校准棋盘", systemImage: "viewfinder")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(inbox.latestImage == nil)

                        Button("恢复自动检测") {
                            boardCalibration = nil
                            recognizer.resetForNewGame()
                            recognitionText = "已恢复自动棋盘检测。"
                        }
                        .buttonStyle(.bordered)
                        .disabled(boardCalibration == nil)
                    }

                    if let calibration = boardCalibration {
                        Text(calibration.redAtBottom ? "手动校准 · 红方在下" : "手动校准 · 红方在上")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }

                    HStack {
                        Circle()
                            .fill(inbox.broadcastStatus == "started" ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text("广播状态：\(inbox.broadcastStatus)")
                            .font(.subheadline)
                        Spacer()
                        if isAnalyzing { ProgressView().scaleEffect(0.8) }
                    }

                    if let date = inbox.lastFrameDate {
                        Text("最新画面：\(date.formatted(date: .omitted, time: .standard))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let error = inbox.errorMessage {
                        Text(error).font(.footnote).foregroundStyle(.red)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("当前行棋方").font(.headline)
                        Picker("当前行棋方", selection: $sideToMove) {
                            Text("红方走").tag("w")
                            Text("黑方走").tag("b")
                        }
                        .pickerStyle(.segmented)
                    }

                    statusCard(title: "棋盘识别", message: recognitionText)
                    statusCard(title: "AI 分析", message: engineText)

                    Text("识别模型和 Pikafish 原生引擎尚未全部接入时，页面会显示明确错误，不会生成虚假的棋局或推荐走法。iOS 也不能让本 App 任意覆盖 JJ 象棋等第三方 App。")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 8)
                }
                .padding()
            }
            .navigationTitle("象棋屏幕识别")
            .onAppear { inbox.start() }
            .onDisappear { inbox.stop() }
            .sheet(isPresented: $showCalibration) {
                if let image = inbox.latestImage {
                    BoardCalibrationView(
                        image: image,
                        onSave: { calibration in
                            boardCalibration = calibration
                            recognizer.resetForNewGame()
                            recognitionText = "手动校准已保存，正在重新识别棋盘…"
                            showCalibration = false
                            recognize(image)
                        },
                        onCancel: { showCalibration = false }
                    )
                }
            }
            .onChange(of: inbox.frameRevision) { _ in
                guard let image = inbox.latestImage else { return }
                recognize(image)
            }
        }
    }

    private func statusCard(title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Text(message)
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.secondary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    private func recognize(_ image: UIImage) {
        guard let cgImage = image.cgImage else {
            recognitionText = "无法读取屏幕帧像素。"
            return
        }

        isAnalyzing = true
        recognizer.recognize(
            frame: CIImage(cgImage: cgImage),
            sideToMove: sideToMove,
            manualCorners: boardCalibration?.quadrilateral,
            redAtBottom: boardCalibration?.redAtBottom ?? true
        ) { result in
            isAnalyzing = false
            switch result {
            case .success(let board):
                recognitionText = "棋盘已稳定识别。\nFEN：\(board.fen)"
                guard board.shouldAnalyzeEngine else {
                    engineText = "局面未变化，跳过重复分析。"
                    return
                }
                EngineManager.shared.analyze(fen: board.fen) { engineResult in
                    switch engineResult {
                    case .success(let analysis):
                        let moveText: String
                        if let notation = try? XiangqiMoveNotationFormatter.format(uciMove: analysis.bestMove, fen: board.fen) {
                            moveText = "\(notation.notation)（\(notation.from) → \(notation.to)）"
                        } else {
                            moveText = "\(analysis.bestMove)（引擎坐标）"
                        }
                        engineText = "评分：\(analysis.score)（\(analysis.scorePerspective)）\n推荐走法：\(moveText)\n搜索深度：\(analysis.depth)"
                    case .failure(let error):
                        engineText = error.localizedDescription
                    }
                }

            case .failure(let error):
                if let pipelineError = error as? BoardRecognitionPipelineError,
                   case .positionNotStable = pipelineError {
                    recognitionText = "棋盘位置尚未稳定，继续等待连续画面确认…"
                } else if let serviceError = error as? BoardFrameServiceError,
                          case .frameAlreadyProcessing = serviceError {
                    // Normal frame dropping while a previous frame is being classified.
                } else {
                    recognitionText = error.localizedDescription
                    engineText = "等待有效棋盘 FEN"
                }
            }
        }
    }
}
