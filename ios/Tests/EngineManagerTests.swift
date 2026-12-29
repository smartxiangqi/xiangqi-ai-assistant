import XCTest
@testable import XiangqiAssistant

/// Deterministic UCI transport used to verify EngineManager without bundling
/// an engine binary or pretending that a real Pikafish engine is present.
private final class FakePikafishTransport: PikafishTransport {
    private let lock = NSLock()
    private var pendingLines: [String] = []
    private(set) var writtenLines: [String] = []
    private(set) var didStart = false
    private(set) var didStop = false

    func start() throws {
        lock.lock()
        didStart = true
        lock.unlock()
    }

    func writeLine(_ line: String) throws {
        lock.lock()
        writtenLines.append(line)
        switch line {
        case "uci":
            pendingLines.append("id name FakePikafish")
            pendingLines.append("uciok")
        case "isready":
            pendingLines.append("readyok")
        default:
            if line.hasPrefix("go depth ") {
                pendingLines.append("info depth 12 score cp 35 nodes 1000 pv a0a1")
                pendingLines.append("bestmove a0a1")
            }
        }
        lock.unlock()
    }

    func readLine(timeout: TimeInterval) throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard !pendingLines.isEmpty else { return nil }
        return pendingLines.removeFirst()
    }

    func stop() {
        lock.lock()
        didStop = true
        lock.unlock()
    }
}

final class EngineManagerTests: XCTestCase {
    private let validFEN = "4k4/9/9/9/9/9/9/9/9/4K4 w - - 0 1"

    func testAnalyzeCompletesWithParsedUCIResult() {
        let transport = FakePikafishTransport()
        let manager = EngineManager(transport: transport)
        let completed = expectation(description: "analysis completion")

        manager.analyze(fen: validFEN, depth: 12, timeout: 2) { result in
            defer { completed.fulfill() }
            guard case .success(let analysis) = result else {
                XCTFail("Expected successful fake UCI analysis, got: \(result)")
                return
            }
            XCTAssertEqual(analysis.bestMove, "a0a1")
            XCTAssertEqual(analysis.depth, "12")
            XCTAssertEqual(analysis.score, "+0.35")
            XCTAssertEqual(analysis.pv, "a0a1")
            XCTAssertEqual(analysis.scorePerspective, "当前行棋方")
        }

        wait(for: [completed], timeout: 3)
        XCTAssertTrue(transport.didStart)
        XCTAssertTrue(transport.writtenLines.contains("uci"))
        XCTAssertTrue(transport.writtenLines.contains("isready"))
        XCTAssertTrue(transport.writtenLines.contains("position fen \(validFEN)"))
        XCTAssertTrue(transport.writtenLines.contains("go depth 12"))
    }

    func testAnalyzeRejectsInvalidFENBeforeStartingTransport() {
        let transport = FakePikafishTransport()
        let manager = EngineManager(transport: transport)
        let completed = expectation(description: "invalid FEN completion")

        manager.analyze(fen: "not-a-fen", timeout: 1) { result in
            defer { completed.fulfill() }
            guard case .failure(let error) = result else {
                XCTFail("Expected invalid FEN failure")
                return
            }
            XCTAssertEqual(error.localizedDescription, "FEN 必须包含有效棋盘和行棋方信息。")
        }

        wait(for: [completed], timeout: 2)
        XCTAssertFalse(transport.didStart)
    }

    func testMoveNotationFormatsRedKingAdvance() throws {
        let move = try XiangqiMoveNotationFormatter.format(
            uciMove: "e9e8",
            fen: validFEN
        )
        XCTAssertEqual(move.notation, "帅五进一")
        XCTAssertEqual(move.from, "e9")
        XCTAssertEqual(move.to, "e8")
    }

    func testAnalyzeReportsMissingNativeTransport() {
        let manager = EngineManager(transport: nil)
        let completed = expectation(description: "missing transport completion")

        manager.analyze(fen: validFEN, timeout: 1) { result in
            defer { completed.fulfill() }
            guard case .failure(let error) = result else {
                XCTFail("Expected missing transport failure")
                return
            }
            XCTAssertEqual(error.localizedDescription, "Pikafish 原生引擎尚未编译并接入。")
        }

        wait(for: [completed], timeout: 2)
    }
}
