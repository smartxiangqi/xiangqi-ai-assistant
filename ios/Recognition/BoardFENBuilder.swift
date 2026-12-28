import Foundation

enum XiangqiBoardError: LocalizedError {
    case wrongSquareCount(Int)
    case missingRedKing
    case missingBlackKing
    case duplicateKing
    case invalidSideToMove
    case pieceCountExceeded(Character)
    case kingOutsidePalace(Character)

    var errorDescription: String? {
        switch self {
        case .wrongSquareCount(let count):
            return "棋盘识别结果应为90个交叉点，当前为\(count)个。"
        case .missingRedKing:
            return "未识别到红帅。"
        case .missingBlackKing:
            return "未识别到黑将。"
        case .duplicateKing:
            return "红帅或黑将数量异常。"
        case .invalidSideToMove:
            return "行棋方只能是 w 或 b。"
        case .pieceCountExceeded(let piece):
            return "棋子数量异常：\(piece)。"
        case .kingOutsidePalace(let king):
            return "\(king) 不在九宫范围内，棋盘方向或识别结果可能错误。"
        }
    }
}

/// A nil classification is an unknown square, never an empty square.
/// Empty squares must be represented explicitly by .empty.
enum XiangqiBoardFENBuilder {
    static func makeFEN(
        squares: [PieceClassification?],
        sideToMove: String
    ) throws -> String {
        guard squares.count == 90 else {
            throw XiangqiBoardError.wrongSquareCount(squares.count)
        }
        guard sideToMove == "w" || sideToMove == "b" else {
            throw XiangqiBoardError.invalidSideToMove
        }

        var redKings = 0
        var blackKings = 0
        var pieceCounts: [Character: Int] = [:]
        var redKingSquare: (row: Int, column: Int)?
        var blackKingSquare: (row: Int, column: Int)?
        var ranks: [String] = []

        for row in 0..<10 {
            var emptyRun = 0
            var rank = ""

            for column in 0..<9 {
                let index = row * 9 + column
                guard let classification = squares[index] else {
                    throw PieceClassifierError.noClassification
                }

                if classification.label.rawValue == "empty" {
                    emptyRun += 1
                    continue
                }

                if emptyRun > 0 {
                    rank += String(emptyRun)
                    emptyRun = 0
                }

                guard let character = classification.label.fenCharacter else {
                    throw PieceClassifierError.noClassification
                }

                pieceCounts[character, default: 0] += 1
                if character == "K" {
                    redKings += 1
                    redKingSquare = (row, column)
                }
                if character == "k" {
                    blackKings += 1
                    blackKingSquare = (row, column)
                }
                rank.append(character)
            }

            if emptyRun > 0 { rank += String(emptyRun) }
            ranks.append(rank)
        }

        guard redKings > 0 else { throw XiangqiBoardError.missingRedKing }
        guard blackKings > 0 else { throw XiangqiBoardError.missingBlackKing }
        guard redKings == 1 && blackKings == 1 else {
            throw XiangqiBoardError.duplicateKing
        }

        // Standard Xiangqi material limits: R2 N2 B2 A2 K1 C2 P5 per side.
        let maximumCounts: [Character: Int] = [
            "R": 2, "N": 2, "B": 2, "A": 2, "K": 1, "C": 2, "P": 5,
            "r": 2, "n": 2, "b": 2, "a": 2, "k": 1, "c": 2, "p": 5
        ]
        for (piece, count) in pieceCounts {
            if count > (maximumCounts[piece] ?? 0) {
                throw XiangqiBoardError.pieceCountExceeded(piece)
            }
        }

        // After orientation normalization, Red's palace is rows 7...9,
        // Black's palace is rows 0...2; both use files 3...5.
        if let king = redKingSquare,
           (!(7...9).contains(king.row) || !(3...5).contains(king.column)) {
            throw XiangqiBoardError.kingOutsidePalace("K")
        }
        if let king = blackKingSquare,
           (!(0...2).contains(king.row) || !(3...5).contains(king.column)) {
            throw XiangqiBoardError.kingOutsidePalace("k")
        }

        // Pikafish expects the complete six-field FEN.
        return "\(ranks.joined(separator: "/")) \(sideToMove) - - 0 1"
    }
}
