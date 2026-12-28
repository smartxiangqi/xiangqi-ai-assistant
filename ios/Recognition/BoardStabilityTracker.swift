import Foundation

enum BoardStabilityDecision {
    case newPosition(String)
    case unchangedPosition(String)

    var fen: String {
        switch self {
        case .newPosition(let fen), .unchangedPosition(let fen): return fen
        }
    }

    var isNewPosition: Bool {
        if case .newPosition = self { return true }
        return false
    }
}

/// Suppresses transient recognition errors and distinguishes a newly published
/// position from a stable, unchanged board. Feed only validated six-field FENs.
final class BoardStabilityTracker {
    private let lock = NSLock()
    private let requiredMatches: Int
    private var candidateFEN: String?
    private var candidateCount = 0
    private var lastPublishedFEN: String?

    init(requiredMatches: Int = 3) {
        self.requiredMatches = max(2, requiredMatches)
    }

    /// Returns nil until the same position is observed in enough consecutive
    /// valid frames. Afterwards returns newPosition once, then unchangedPosition
    /// for repeated frames until the board changes.
    func ingest(validFEN: String) -> BoardStabilityDecision? {
        lock.lock()
        defer { lock.unlock() }

        if candidateFEN == validFEN {
            candidateCount += 1
        } else {
            candidateFEN = validFEN
            candidateCount = 1
        }

        guard candidateCount >= requiredMatches else { return nil }

        if lastPublishedFEN == validFEN {
            return .unchangedPosition(validFEN)
        }

        lastPublishedFEN = validFEN
        return .newPosition(validFEN)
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
