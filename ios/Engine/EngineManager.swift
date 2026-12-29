import Foundation

/// Transport implemented by the iOS native Pikafish bridge.
/// The bridge must run Pikafish in-process; iOS apps cannot launch an arbitrary
/// downloaded executable with Process().
protocol PikafishTransport: AnyObject {
    func start() throws
    func writeLine(_ line: String) throws
    /// Returns nil when no complete line arrives before timeout.
    func readLine(timeout: TimeInterval) throws -> String?
    func stop()
}

enum XiangqiEngineError: LocalizedError {
    case transportNotConfigured
    case handshakeTimeout
    case engineNotReady
    case invalidFEN
    case searchTimeout
    case engineExited(String)

    var errorDescription: String? {
        switch self {
        case .transportNotConfigured:
            return "Pikafish 原生引擎尚未编译并接入。"
        case .handshakeTimeout:
            return "Pikafish UCI 握手超时。"
        case .engineNotReady:
            return "Pikafish 未返回 readyok。"
        case .invalidFEN:
            return "FEN 必须包含有效棋盘和行棋方信息。"
        case .searchTimeout:
            return "Pikafish 搜索超时。"
        case .engineExited(let message):
            return "Pikafish 引擎异常：\(message)"
        }
    }
}

/// score is from the side-to-move perspective, as reported by UCI.
/// bestMove and pv are raw UCI coordinates; Chinese notation conversion
/// requires the board position and a legal-move formatter.
struct EngineResult {
    let score: String
    let bestMove: String
    let depth: String
    let pv: String?
    let scoreCentipawns: Int?
    let scorePerspective: String
}

final class EngineManager {
    static let shared = EngineManager(transport: nil)

    private var transport: PikafishTransport?
    private let queue = DispatchQueue(label: "xiangqi.pikafish.engine", qos: .userInitiated)
    private var isStarted = false

    init(transport: PikafishTransport?) {
        self.transport = transport
    }

    /// Install the native C/C++ bridge before the first analysis request.
    /// Call once during app startup, not while a search is running.
    func configure(transport: PikafishTransport) {
        queue.sync {
            self.transport?.stop()
            self.transport = transport
            self.isStarted = false
        }
    }

    /// Analyse one position. The callback is always delivered on the main queue.
    /// Requires a complete six-field FEN so the side to move can never be guessed.
    func analyze(
        fen: String,
        depth: Int = 16,
        timeout: TimeInterval = 20,
        completion: @escaping (Result<EngineResult, Error>) -> Void
    ) {
        queue.async {
            do {
                guard let transport = self.transport else {
                    throw XiangqiEngineError.transportNotConfigured
                }
                let normalizedFEN = try Self.normalizeFEN(fen)
                try self.ensureStarted(using: transport)

                try transport.writeLine("position fen \(normalizedFEN)")
                try transport.writeLine("go depth \(max(1, min(depth, 40)))")

                var latestDepth = 0
                var latestScore = "分析中"
                var latestCP: Int?
                var latestPV: String?
                let deadline = Date().addingTimeInterval(timeout)
                var bestMove: String?

                while Date() < deadline {
                    guard let line = try transport.readLine(timeout: 0.25) else {
                        continue
                    }
                    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty { continue }

                    if trimmed.hasPrefix("info ") {
                        let info = Self.parseInfo(trimmed)
                        if let d = info.depth { latestDepth = d }
                        if let cp = info.centipawns {
                            latestCP = cp
                            latestScore = Self.formatScore(cp)
                        } else if let mate = info.mate {
                            latestScore = "杀棋 \(mate)"
                        }
                        if let pv = info.pv { latestPV = pv }
                    } else if trimmed.hasPrefix("bestmove ") {
                        let fields = trimmed.split(separator: " ")
                        if fields.count >= 2 {
                            bestMove = String(fields[1])
                        }
                        break
                    } else if trimmed.contains("CRITICAL ERROR") {
                        throw XiangqiEngineError.engineExited(trimmed)
                    }
                }

                guard let move = bestMove else {
                    try? transport.writeLine("stop")
                    throw XiangqiEngineError.searchTimeout
                }

                let result = EngineResult(
                    score: latestScore,
                    bestMove: move,
                    depth: String(latestDepth),
                    pv: latestPV,
                    scoreCentipawns: latestCP,
                    scorePerspective: "当前行棋方"
                )
                DispatchQueue.main.async { completion(.success(result)) }
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }
    }

    func shutdown() {
        queue.async {
            self.transport?.stop()
            self.isStarted = false
        }
    }

    private func ensureStarted(using transport: PikafishTransport) throws {
        guard !isStarted else { return }

        try transport.start()
        try transport.writeLine("uci")
        guard try waitFor("uciok", timeout: 10, using: transport) else {
            throw XiangqiEngineError.handshakeTimeout
        }

        // These are standard UCI options. If a particular build omits one,
        // Pikafish generally ignores unsupported setoption names.
        try transport.writeLine("setoption name Threads value 2")
        try transport.writeLine("setoption name Hash value 64")
        try transport.writeLine("isready")
        guard try waitFor("readyok", timeout: 10, using: transport) else {
            throw XiangqiEngineError.engineNotReady
        }
        isStarted = true
    }

    private func waitFor(
        _ expected: String,
        timeout: TimeInterval,
        using transport: PikafishTransport
    ) throws -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let line = try transport.readLine(timeout: 0.25),
               line.trimmingCharacters(in: .whitespacesAndNewlines) == expected {
                return true
            }
        }
        return false
    }

    private static func normalizeFEN(_ input: String) throws -> String {
        let fields = input.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard fields.count == 6,
              fields[1] == "w" || fields[1] == "b",
              let halfmove = Int(fields[4]), halfmove >= 0,
              let fullmove = Int(fields[5]), fullmove >= 1 else {
            throw XiangqiEngineError.invalidFEN
        }

        let ranks = fields[0].split(separator: "/", omittingEmptySubsequences: false)
        guard ranks.count == 10 else {
            throw XiangqiEngineError.invalidFEN
        }

        let validPieces = Set("RNBAKCP rnbakcp".filter { $0 != " " })
        for rank in ranks {
            var files = 0
            for character in rank {
                if let emptyCount = character.wholeNumberValue {
                    guard (1...9).contains(emptyCount) else {
                        throw XiangqiEngineError.invalidFEN
                    }
                    files += emptyCount
                } else {
                    guard validPieces.contains(character) else {
                        throw XiangqiEngineError.invalidFEN
                    }
                    files += 1
                }
            }
            guard files == 9 else {
                throw XiangqiEngineError.invalidFEN
            }
        }

        return fields.joined(separator: " ")
    }

    private static func parseInfo(_ line: String) -> (depth: Int?, centipawns: Int?, mate: Int?, pv: String?) {
        let tokens = line.split(separator: " ").map(String.init)
        var depth: Int?
        var cp: Int?
        var mate: Int?
        var pv: String?

        for index in tokens.indices {
            switch tokens[index] {
            case "depth" where index + 1 < tokens.count:
                depth = Int(tokens[index + 1])
            case "score" where index + 2 < tokens.count:
                if tokens[index + 1] == "cp" {
                    cp = Int(tokens[index + 2])
                } else if tokens[index + 1] == "mate" {
                    mate = Int(tokens[index + 2])
                }
            case "pv" where index + 1 < tokens.count:
                pv = tokens[(index + 1)...].joined(separator: " ")
                return (depth, cp, mate, pv)
            default:
                break
            }
        }
        return (depth, cp, mate, pv)
    }

    private static func formatScore(_ centipawns: Int) -> String {
        let value = Double(centipawns) / 100.0
        return String(format: "%+.2f", value)
    }
}
