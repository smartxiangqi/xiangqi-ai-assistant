import SwiftUI

struct AnalysisOverlayView: View {
    let fen: String
    let score: String
    let depth: String
    let timeText: String
    let statusMessage: String
    let bestMove: String
    let countdown: String
    var onClose: (() -> Void)? = nil

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "chessboard")
                    .font(.headline)
                Text("象棋 AI 分析")
                    .font(.headline)
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        scale = 1
                        lastScale = 1
                        offset = .zero
                        lastOffset = .zero
                    }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .accessibilityLabel("还原窗口大小和位置")

                if let onClose {
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .accessibilityLabel("关闭分析窗口")
                }
            }

            Divider()

            HStack(alignment: .top, spacing: 12) {
                BoardPreviewView(fen: fen)
                    .frame(width: 132)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.primary.opacity(0.18), lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 9) {
                    metric(title: "局面评分", value: score)
                    metric(title: "推荐走法", value: bestMove)
                    metric(title: "搜索深度", value: depth)
                    metric(title: "分析耗时", value: timeText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Spacer(minLength: 4)
                if !countdown.isEmpty {
                    Text(countdown)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .frame(width: 320)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
        .scaleEffect(scale)
        .offset(offset)
        .gesture(
            SimultaneousGesture(
                DragGesture()
                    .onChanged { value in
                        offset = CGSize(
                            width: lastOffset.width + value.translation.width,
                            height: lastOffset.height + value.translation.height
                        )
                    }
                    .onEnded { _ in
                        lastOffset = offset
                    },
                MagnificationGesture()
                    .onChanged { value in
                        scale = min(max(lastScale * value, 0.7), 1.8)
                    }
                    .onEnded { _ in
                        lastScale = scale
                    }
            )
        )
        .onTapGesture(count: 2) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                scale = 1
                lastScale = 1
                offset = .zero
                lastOffset = .zero
            }
        }
    }

    private var statusColor: Color {
        let text = statusMessage.lowercased()
        if text.contains("完成") || text.contains("ready") {
            return .green
        }
        if text.contains("失败") || text.contains("error") {
            return .red
        }
        return .orange
    }

    private func metric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value.isEmpty ? "--" : value)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
    }
}
