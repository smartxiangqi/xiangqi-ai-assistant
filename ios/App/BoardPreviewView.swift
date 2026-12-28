import SwiftUI

private struct XiangqiPreviewPiece: Identifiable {
    let id: Int
    let file: Int
    let rank: Int
    let fen: Character
    let title: String
    let isRed: Bool
}

struct BoardPreviewView: View {
    let fen: String

    private let boardColor = Color(red: 0.88, green: 0.74, blue: 0.50)
    private let lineColor = Color.black.opacity(0.78)

    private var pieces: [XiangqiPreviewPiece] {
        let boardField = fen.split(whereSeparator: { $0 == " " }).first ?? Substring(fen)
        let ranks = boardField.split(separator: "/", omittingEmptySubsequences: false)
        guard ranks.count == 10 else { return [] }

        let names: [Character: String] = [
            "R": "車", "N": "馬", "B": "相", "A": "仕", "K": "帥", "C": "炮", "P": "兵",
            "r": "車", "n": "馬", "b": "象", "a": "士", "k": "將", "c": "炮", "p": "卒"
        ]

        var output: [XiangqiPreviewPiece] = []
        for (rankIndex, rank) in ranks.enumerated() {
            var file = 0
            for character in rank {
                if let count = character.wholeNumberValue, (1...9).contains(count) {
                    file += count
                } else if let title = names[character], file < 9 {
                    output.append(
                        XiangqiPreviewPiece(
                            id: rankIndex * 9 + file,
                            file: file,
                            rank: rankIndex,
                            fen: character,
                            title: title,
                            isRed: character.isUppercase
                        )
                    )
                    file += 1
                } else {
                    // Invalid FEN characters are ignored in the preview, not interpreted as pieces.
                    file += 1
                }
                if file > 9 { break }
            }
            if file != 9 { return [] }
        }
        return output
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let marginX = min(width * 0.07, 12)
            let marginY = min(height * 0.055, 12)
            let boardWidth = max(0, width - marginX * 2)
            let boardHeight = max(0, height - marginY * 2)
            let cellWidth = boardWidth / 8
            let cellHeight = boardHeight / 9

            ZStack {
                Rectangle().fill(boardColor)

                Canvas { context, size in
                    let left = marginX
                    let right = width - marginX
                    let top = marginY
                    let bottom = height - marginY
                    var lines = Path()

                    // Ten horizontal ranks.
                    for rank in 0...9 {
                        let y = top + CGFloat(rank) * cellHeight
                        lines.move(to: CGPoint(x: left, y: y))
                        lines.addLine(to: CGPoint(x: right, y: y))
                    }

                    // Outer files and the central file cross the river.
                    for file in 0...8 {
                        let x = left + CGFloat(file) * cellWidth
                        if file == 0 || file == 4 || file == 8 {
                            lines.move(to: CGPoint(x: x, y: top))
                            lines.addLine(to: CGPoint(x: x, y: bottom))
                        } else {
                            let riverY = top + 4.5 * cellHeight
                            lines.move(to: CGPoint(x: x, y: top))
                            lines.addLine(to: CGPoint(x: x, y: riverY - cellHeight * 0.5))
                            lines.move(to: CGPoint(x: x, y: riverY + cellHeight * 0.5))
                            lines.addLine(to: CGPoint(x: x, y: bottom))
                        }
                    }

                    // Palace diagonals.
                    for baseRank in [0, 7] {
                        let y1 = top + CGFloat(baseRank) * cellHeight
                        let y2 = top + CGFloat(baseRank + 2) * cellHeight
                        let x1 = left + 3 * cellWidth
                        let x2 = left + 5 * cellWidth
                        lines.move(to: CGPoint(x: x1, y: y1))
                        lines.addLine(to: CGPoint(x: x2, y: y2))
                        lines.move(to: CGPoint(x: x2, y: y1))
                        lines.addLine(to: CGPoint(x: x1, y: y2))
                    }

                    context.stroke(lines, with: .color(lineColor), lineWidth: 1)
                }

                // River label.
                Text("楚河                         漢界")
                    .font(.system(size: max(7, min(width, height) * 0.075), weight: .semibold))
                    .foregroundStyle(Color.black.opacity(0.48))
                    .position(x: width / 2, y: marginY + 4.5 * cellHeight)

                ForEach(pieces) { piece in
                    let x = marginX + CGFloat(piece.file) * cellWidth
                    let y = marginY + CGFloat(piece.rank) * cellHeight
                    let diameter = min(cellWidth, cellHeight) * 0.78

                    Text(piece.title)
                        .font(.system(size: diameter * 0.62, weight: .bold, design: .serif))
                        .foregroundStyle(piece.isRed ? Color(red: 0.72, green: 0.08, blue: 0.06) : .black)
                        .frame(width: diameter, height: diameter)
                        .background(Circle().fill(Color(red: 0.96, green: 0.86, blue: 0.68)))
                        .overlay(Circle().stroke(piece.isRed ? Color.red.opacity(0.8) : Color.black.opacity(0.8), lineWidth: 1))
                        .position(x: x, y: y)
                }

                if pieces.isEmpty {
                    Text("等待有效棋局")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .clipped()
        }
        .aspectRatio(8.0 / 9.0, contentMode: .fit)
        .accessibilityLabel("中国象棋棋盘预览")
    }
}
