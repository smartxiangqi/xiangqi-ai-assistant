import Foundation

/// Suppresses transient recognition errors and prevents re-running the engine
/// for an unchanged position. Feed only fully validated six-field FEN strings.
final class BoardStabilityTracker {
    private let lock = NSLock()
    private let requiredMatches: Int
    private var candidateFEN: String?
    private var candidateCount = 0
    private var lastPublishedFEN: String?

    init(requiredMatches: Int = 3) {
        self.requiredMatches = max(2, requiredMatches)
    }

    /// Returns a FEN only when the same complete position has been observed
    /// in the required number of consecutive valid frames, and it differs
    /// from the last published position.
    func ingest(validFEN: String) -> String? {
        lock.lock()
        defer { lock.unlock() }

        if candidateFEN == validFEN {
            candidateCount += 1
        } else {
            candidateFEN = validFEN
            candidateCount = 1
        }

        guard candidateCount >= requiredMatches,
              lastPublishedFEN != validFEN else {
            return nil
        }

        lastPublishedFEN = validFEN
        return validFEN
    }

    /// Call when a frame cannot be confidently recognized. This breaks the
    /// consecutive-frame sequence so a failed frame cannot be skipped over.
    func ingestFailure() {
        lock.lock()
        candidateFEN = nil
        candidateCount = 0
        lock.unlock()
    }

    /// Use when a new broadcast/game session begins.
    func reset() {
        lock.lock()
        candidateFEN = nil
        candidateCount = 0
        lastPublishedFEN = nil
        lock.unlock()
    }
}
