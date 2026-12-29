import SwiftUI

struct BoardCalibration {
    let quadrilateral: BoardQuadrilateral
    let redAtBottom: Bool
}

/// Lets the user mark the four outer board corners on a captured frame.
/// Stored points are normalized in displayed-image coordinates (top-left origin).
struct BoardCalibrationView: View {
    let image: UIImage
    let onSave: (BoardCalibration) -> Void
    let onCancel: () -> Void

    // Display order: top-left, top-right, bottom-right, bottom-left.
    @State private var points: [CGPoint] = [
        CGPoint(x: 0.08, y: 0.08),
        CGPoint(x: 0.92, y: 0.08),
        CGPoint(x: 0.92, y: 0.92),
        CGPoint(x: 0.08, y: 0.92)
    ]
    @State private var validationMessage: String?
    @State private var redAtBottom = true

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                Text("拖动四个圆点，让边框贴合棋盘最外侧四个角。")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)

                GeometryReader { proxy in
                    let rect = fittedImageRect(in: proxy.size)
                    ZStack {
                        Color.black.opacity(0.9)
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(width: proxy.size.width, height: proxy.size.height)

                        Path { path in
                            guard points.count == 4 else { return }
                            let positions = points.map {
                                CGPoint(x: rect.minX + $0.x * rect.width,
                                        y: rect.minY + $0.y * rect.height)
                            }
                            path.move(to: positions[0])
                            for point in positions.dropFirst() { path.addLine(to: point) }
                            path.closeSubpath()
                        }
                        .stroke(Color.yellow, style: StrokeStyle(lineWidth: 2, dash: [7, 4]))

                        ForEach(0..<4, id: \.self) { index in
                            Circle()
                                .fill(Color.yellow)
                                .frame(width: 30, height: 30)
                                .overlay(Circle().stroke(Color.black, lineWidth: 2))
                                .position(
                                    x: rect.minX + points[index].x * rect.width,
                                    y: rect.minY + points[index].y * rect.height
                                )
                                .gesture(
                                    DragGesture(minimumDistance: 0, coordinateSpace: .named("calibrationCanvas"))
                                        .onChanged { value in
                                            let x = min(max((value.location.x - rect.minX) / rect.width, 0), 1)
                                            let y = min(max((value.location.y - rect.minY) / rect.height, 0), 1)
                                            points[index] = CGPoint(x: x, y: y)
                                        }
                                )
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .coordinateSpace(name: "calibrationCanvas")
                }
                .frame(minHeight: 300)

                if let validationMessage {
                    Text(validationMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("红方所在方向").font(.headline)
                    Picker("红方所在方向", selection: $redAtBottom) {
                        Text("红方在下").tag(true)
                        Text("红方在上").tag(false)
                    }
                    .pickerStyle(.segmented)
                    Text("请按当前棋盘实际画面选择。选择错误会导致 FEN 方向颠倒。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .navigationTitle("手动校准棋盘")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { saveCorners() }
                }
            }
        }
    }

    private func fittedImageRect(in size: CGSize) -> CGRect {
        let imageSize = image.size
        guard size.width > 0, size.height > 0,
              imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = min(size.width / imageSize.width, size.height / imageSize.height)
        let fitted = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(x: (size.width - fitted.width) / 2,
                      y: (size.height - fitted.height) / 2,
                      width: fitted.width, height: fitted.height)
    }

    private func saveCorners() {
        // Convert displayed top-left-origin points to Vision's lower-left origin.
        do {
            let quadrilateral = try BoardQuadrilateral(
                topLeft: CGPoint(x: points[0].x, y: 1 - points[0].y),
                topRight: CGPoint(x: points[1].x, y: 1 - points[1].y),
                bottomRight: CGPoint(x: points[2].x, y: 1 - points[2].y),
                bottomLeft: CGPoint(x: points[3].x, y: 1 - points[3].y)
            )
            onSave(BoardCalibration(quadrilateral: quadrilateral, redAtBottom: redAtBottom))
        } catch {
            validationMessage = "四个角的位置无效，请重新调整，避免交叉或重叠。"
        }
    }
}
