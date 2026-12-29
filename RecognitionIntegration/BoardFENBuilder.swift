import Foundation

enum XiangqiBoardError: LocalizedError {
    case wrongSquareCount(Int)
    case missingRedKing
    case missingBlackKing
    case duplicateKing
    case invalidSideToMove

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

                if character == "K" { redKings += 1 }
                if character == "k" { blackKings += 1 }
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

        // Pikafish expects the complete six-field FEN.
        return "\(ranks.joined(separator: "/")) \(sideToMove) - - 0 1"
    }
}
