import Foundation

enum BoardStabilityDecision {
    case warmingUp(matches: Int, required: Int)
    case newPosition(fen: String)
    case unchanged(fen: String)
}

final class BoardStabilityTracker {
    private let lock = NSLock()
    private let requiredMatches: Int
    private var candidateFEN: String?
    private var candidateCount = 0
    private var lastPublishedFEN: String?

    init(requiredMatches: Int = 3) {
        self.requiredMatches = max(2, requiredMatches)
    }

    func ingestDecision(validFEN: String) -> BoardStabilityDecision {
        lock.lock()
        defer { lock.unlock() }

        if candidateFEN == validFEN {
            candidateCount += 1
        } else {
            candidateFEN = validFEN
            candidateCount = 1
        }

        guard candidateCount >= requiredMatches else {
            return .warmingUp(matches: candidateCount, required: requiredMatches)
        }
        guard lastPublishedFEN != validFEN else {
            return .unchanged(fen: validFEN)
        }

        lastPublishedFEN = validFEN
        return .newPosition(fen: validFEN)
    }

    func ingest(validFEN: String) -> String? {
        if case .newPosition(let fen) = ingestDecision(validFEN: validFEN) {
            return fen
        }
        return nil
    }

    func ingestFailure() {
        lock.lock()
        candidateFEN = nil
        candidateCount = 0
        lock.unlock()
    }

    func reset() {
        lock.lock()
        candidateFEN = nil
        candidateCount = 0
        lastPublishedFEN = nil
        lock.unlock()
    }
}
