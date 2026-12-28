import SwiftUI

struct XiangqiMonitorView: View {
    @StateObject private var inbox = FrameInbox()
    @State private var recognitionText = "等待屏幕广播画面…"
    @State private var isAnalyzing = false
    private let analyzer = BoardFrameAnalyzer()

    var body: some View {
        NavigationView {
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
                            .overlay(Text("启动系统屏幕广播后，这里会显示最新画面").multilineTextAlignment(.center).padding())
                    }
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
                    Text("棋盘识别").font(.headline)
                    Text(recognitionText)
                        .font(.footnote)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color.secondary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                Text("提示：iOS 仅在本 App 前台时持续读取并显示共享帧。切换到 JJ 象棋后，本页面不能作为任意悬浮窗覆盖在游戏上。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle("象棋屏幕识别")
            .onAppear { inbox.start() }
            .onDisappear { inbox.stop() }
            .onChange(of: inbox.frameRevision) { _ in
                guard let image = inbox.latestImage else { return }
                Task { await analyze(image) }
            }
        }
    }

    @MainActor
    private func analyze(_ image: UIImage) async {
        guard !isAnalyzing else { return }
        isAnalyzing = true
        defer { isAnalyzing = false }
        let result = await analyzer.analyze(image)
        var lines = result.recognizedPieces.isEmpty
            ? ["尚未识别到棋子"]
            : result.recognizedPieces
        lines.append(contentsOf: result.warnings)
        recognitionText = lines.joined(separator: "\n")
    }
}
