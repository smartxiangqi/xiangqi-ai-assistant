import Foundation

/// The 15 labels used by the Core ML Xiangqi piece classifier.
/// Keep these raw values identical to the names of the training-data folders.
enum XiangqiPieceLabel: String, CaseIterable, Codable {
    case empty
    case redR = "red_r"
    case redN = "red_n"
    case redB = "red_b"
    case redA = "red_a"
    case redK = "red_k"
    case redC = "red_c"
    case redP = "red_p"
    case blackR = "black_r"
    case blackN = "black_n"
    case blackB = "black_b"
    case blackA = "black_a"
    case blackK = "black_k"
    case blackC = "black_c"
    case blackP = "black_p"

    /// Xiangqi FEN convention used by this project: red is uppercase, black lowercase.
    var fenCharacter: Character? {
        switch self {
        case .empty: return nil
        case .redR: return "R"
        case .redN: return "N"
        case .redB: return "B"
        case .redA: return "A"
        case .redK: return "K"
        case .redC: return "C"
        case .redP: return "P"
        case .blackR: return "r"
        case .blackN: return "n"
        case .blackB: return "b"
        case .blackA: return "a"
        case .blackK: return "k"
        case .blackC: return "c"
        case .blackP: return "p"
        }
    }
}

/// Recognition is deliberately three-state. An uncertain square must never be
/// silently treated as an empty square.
enum XiangqiCellRecognition {
    case unknown
    case empty
    case piece(XiangqiPieceLabel)
}

enum XiangqiFENError: LocalizedError {
    case wrongCellCount(Int)
    case unknownCell(row: Int, column: Int)
    case invalidLabel(String)
    case missingRedGeneral
    case missingBlackGeneral
    case duplicateRedGeneral
    case duplicateBlackGeneral
    case invalidSideToMove

    var errorDescription: String? {
        switch self {
        case .wrongCellCount(let count):
            return "棋盘应有90个交叉点，实际收到\(count)个识别结果。"
        case .unknownCell(let row, let column):
            return "第\(row + 1)行第\(column + 1)列尚未可靠识别。"
        case .invalidLabel(let label):
            return "模型返回了未定义的分类标签：\(label)。"
        case .missingRedGeneral:
            return "没有识别到红帅。"
        case .missingBlackGeneral:
            return "没有识别到黑将。"
        case .duplicateRedGeneral:
            return "识别到多个红帅，棋盘结果无效。"
        case .duplicateBlackGeneral:
            return "识别到多个黑将，棋盘结果无效。"
        case .invalidSideToMove:
            return "行棋方只能是 w（红方）或 b（黑方）。"
        }
    }
}

struct XiangqiFENOutput {
    let board: String
    let sideToMove: String

    /// Board-only FEN is useful for display and compatibility with existing code.
    var boardFEN: String { board }

    /// Complete six-field FEN accepted by many Xiangqi engines.
    var fullFEN: String { "\(board) \(sideToMove) - - 0 1" }
}

enum XiangqiFENBuilder {
    static let rowCount = 10
    static let columnCount = 9
    static let cellCount = rowCount * columnCount

    /// Build FEN only when all 90 intersections have a confident classification.
    /// The caller must pass the model's top label only after applying its confidence threshold.
    static func build(
        from cells: [XiangqiCellRecognition],
        sideToMove: String
    ) throws -> XiangqiFENOutput {
        guard sideToMove == "w" || sideToMove == "b" else {
            throw XiangqiFENError.invalidSideToMove
        }
        guard cells.count == cellCount else {
            throw XiangqiFENError.wrongCellCount(cells.count)
        }

        var ranks: [String] = []
        var redGeneralCount = 0
        var blackGeneralCount = 0

        for row in 0..<rowCount {
            var rank = ""
            var emptyRun = 0

            for column in 0..<columnCount {
                let index = row * columnCount + column
                let fenPiece: Character?

                switch cells[index] {
                case .unknown:
                    throw XiangqiFENError.unknownCell(row: row, column: column)
                case .empty:
                    fenPiece = nil
                case .piece(let label):
                    guard let character = label.fenCharacter else {
                        // A piece(.empty) is a caller error; use .empty instead.
                        throw XiangqiFENError.invalidLabel(label.rawValue)
                    }
                    fenPiece = character
                }

                if let character = fenPiece {
                    if emptyRun > 0 {
                        rank += String(emptyRun)
                        emptyRun = 0
                    }
                    rank.append(character)
                    if character == "K" { redGeneralCount += 1 }
                    if character == "k" { blackGeneralCount += 1 }
                } else {
                    emptyRun += 1
                }
            }

            if emptyRun > 0 {
                rank += String(emptyRun)
            }
            ranks.append(rank)
        }

        guard redGeneralCount > 0 else { throw XiangqiFENError.missingRedGeneral }
        guard blackGeneralCount > 0 else { throw XiangqiFENError.missingBlackGeneral }
        guard redGeneralCount == 1 else { throw XiangqiFENError.duplicateRedGeneral }
        guard blackGeneralCount == 1 else { throw XiangqiFENError.duplicateBlackGeneral }

        return XiangqiFENOutput(
            board: ranks.joined(separator: "/"),
            sideToMove: sideToMove
        )
    }

    /// Convert a raw Vision/Core ML label into the typed recognition result.
    /// Unknown or low-confidence predictions should be passed as nil and remain .unknown.
    static func cell(
        from modelLabel: String?,
        confidence: Float,
        minimumConfidence: Float = 0.75
    ) throws -> XiangqiCellRecognition {
        guard let modelLabel else { return .unknown }
        guard let label = XiangqiPieceLabel(rawValue: modelLabel) else {
            throw XiangqiFENError.invalidLabel(modelLabel)
        }
        guard confidence >= minimumConfidence else { return .unknown }
        return label == .empty ? .empty : .piece(label)
    }
}
