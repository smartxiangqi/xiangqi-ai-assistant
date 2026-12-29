import Foundation

/// Converts a legal Pikafish/UCI move (for example "h2e2") into Chinese
/// Xiangqi notation using the exact pre-move six-field FEN.
/// The engine remains responsible for legal-move generation; this formatter
/// rejects malformed coordinates and movement shapes it cannot represent.
struct XiangqiMoveNotation {
    let notation: String
    let from: String
    let to: String
    let pieceName: String
}

enum XiangqiMoveNotationError: LocalizedError {
    case invalidFEN
    case invalidMove
    case emptyOrigin
    case wrongSideToMove
    case ownPieceAtDestination
    case unsupportedMovement

    var errorDescription: String? {
        switch self {
        case .invalidFEN: return "无法根据当前 FEN 生成中文棋谱。"
        case .invalidMove: return "引擎返回的走法坐标无效。"
        case .emptyOrigin: return "推荐走法的起点没有棋子。"
        case .wrongSideToMove: return "推荐走法与当前行棋方不一致。"
        case .ownPieceAtDestination: return "推荐走法的终点存在己方棋子。"
        case .unsupportedMovement: return "无法将该走法转换为中文记谱。"
        }
    }
}

enum XiangqiMoveNotationFormatter {
    private struct Piece {
        let symbol: Character
        let isRed: Bool

        var name: String {
            switch (isRed, symbol) {
            case (true, "R"): return "车"
            case (true, "N"): return "马"
            case (true, "B"): return "相"
            case (true, "A"): return "仕"
            case (true, "K"): return "帅"
            case (true, "C"): return "炮"
            case (true, "P"): return "兵"
            case (false, "r"): return "车"
            case (false, "n"): return "马"
            case (false, "b"): return "象"
            case (false, "a"): return "士"
            case (false, "k"): return "将"
            case (false, "c"): return "炮"
            case (false, "p"): return "卒"
            default: return ""
            }
        }
    }

    private struct Square {
        let file: Int
        let rank: Int
        var coordinate: String {
            "\(Character(UnicodeScalar(97 + file)!))\(rank)"
        }
    }

    static func format(uciMove: String, fen: String) throws -> XiangqiMoveNotation {
        let fields = fen.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard fields.count == 6, fields[1] == "w" || fields[1] == "b" else {
            throw XiangqiMoveNotationError.invalidFEN
        }
        let rows = fields[0].split(separator: "/", omittingEmptySubsequences: false)
        guard rows.count == 10 else { throw XiangqiMoveNotationError.invalidFEN }

        var board = Array(repeating: Array<Piece?>(repeating: nil, count: 9), count: 10)
        for (rank, row) in rows.enumerated() {
            var file = 0
            for character in row {
                if let count = character.wholeNumberValue {
                    guard (1...9).contains(count) else { throw XiangqiMoveNotationError.invalidFEN }
                    file += count
                } else {
                    guard file < 9, let piece = makePiece(character) else {
                        throw XiangqiMoveNotationError.invalidFEN
                    }
                    board[rank][file] = piece
                    file += 1
                }
            }
            guard file == 9 else { throw XiangqiMoveNotationError.invalidFEN }
        }

        let move = uciMove.lowercased()
        let chars = Array(move)
        guard chars.count == 4,
              let fromFile = chars[0].asciiValue, (97...105).contains(fromFile),
              let fromRank = chars[1].wholeNumberValue, (0...9).contains(fromRank),
              let toFile = chars[2].asciiValue, (97...105).contains(toFile),
              let toRank = chars[3].wholeNumberValue, (0...9).contains(toRank) else {
            throw XiangqiMoveNotationError.invalidMove
        }

        let from = Square(file: Int(fromFile - 97), rank: fromRank)
        let to = Square(file: Int(toFile - 97), rank: toRank)
        guard from.file != to.file || from.rank != to.rank else {
            throw XiangqiMoveNotationError.invalidMove
        }
        guard let piece = board[from.rank][from.file] else {
            throw XiangqiMoveNotationError.emptyOrigin
        }
        let redToMove = fields[1] == "w"
        guard piece.isRed == redToMove else { throw XiangqiMoveNotationError.wrongSideToMove }
        if let target = board[to.rank][to.file], target.isRed == piece.isRed {
            throw XiangqiMoveNotationError.ownPieceAtDestination
        }

        let dx = to.file - from.file
        let dy = to.rank - from.rank
        let absDX = abs(dx)
        let absDY = abs(dy)
        let isForward = piece.isRed ? dy < 0 : dy > 0
        let action: String
        let value: Int

        if dy == 0 {
            action = "平"
            value = fileNumber(to.file, red: piece.isRed)
        } else {
            guard isForward || dy != 0 else { throw XiangqiMoveNotationError.unsupportedMovement }
            action = isForward ? "进" : "退"
            switch piece.symbol.uppercased() {
            case "N", "B", "A":
                value = fileNumber(to.file, red: piece.isRed)
            default:
                value = absDY
            }
        }

        let geometryIsSupported: Bool
        switch piece.symbol.uppercased() {
        case "R", "C", "K":
            geometryIsSupported = dx == 0 || dy == 0
        case "N":
            geometryIsSupported = (absDX == 1 && absDY == 2) || (absDX == 2 && absDY == 1)
        case "B":
            geometryIsSupported = absDX == 2 && absDY == 2
        case "A":
            geometryIsSupported = absDX == 1 && absDY == 1
        case "P":
            geometryIsSupported = (dx == 0 && absDY == 1 && isForward) || (dy == 0 && absDX == 1 && hasCrossedRiver(from.rank, red: piece.isRed))
        default:
            geometryIsSupported = false
        }
        guard geometryIsSupported else { throw XiangqiMoveNotationError.unsupportedMovement }

        let prefix: String
        let peers = (0..<10).compactMap { rank -> Int? in
            guard rank != from.rank,
                  let other = board[rank][from.file],
                  other.symbol == piece.symbol else { return nil }
            return rank
        }
        if peers.isEmpty {
            prefix = piece.name + chineseNumber(fileNumber(from.file, red: piece.isRed))
        } else {
            let sameFileRanks = (peers + [from.rank]).sorted()
            let ordered = piece.isRed ? sameFileRanks : Array(sameFileRanks.reversed())
            guard let index = ordered.firstIndex(of: from.rank) else {
                throw XiangqiMoveNotationError.unsupportedMovement
            }
            let positions = ["前", "中", "后"]
            guard index < positions.count else { throw XiangqiMoveNotationError.unsupportedMovement }
            prefix = positions[index] + piece.name
        }

        return XiangqiMoveNotation(
            notation: prefix + action + chineseNumber(value),
            from: from.coordinate,
            to: to.coordinate,
            pieceName: piece.name
        )
    }

    private static func makePiece(_ symbol: Character) -> Piece? {
        guard "RNBAKCP rnbakcp".contains(symbol), symbol != " " else { return nil }
        return Piece(symbol: symbol, isRed: symbol.isUppercase)
    }

    private static func fileNumber(_ file: Int, red: Bool) -> Int {
        red ? 9 - file : file + 1
    }

    private static func hasCrossedRiver(_ rank: Int, red: Bool) -> Bool {
        red ? rank <= 4 : rank >= 5
    }

    private static func chineseNumber(_ value: Int) -> String {
        let numbers = ["", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
        guard (1...9).contains(value) else { return String(value) }
        return numbers[value]
    }
}
