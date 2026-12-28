import XCTest
@testable import XiangqiAssistant

final class XiangqiMoveNotationTests: XCTestCase {
    func testRedRookForwardMove() throws {
        let fen = "4k4/9/9/9/9/9/9/9/9/R3K4 w - - 0 1"
        let move = try XiangqiMoveNotationFormatter.format(uciMove: "a9a8", fen: fen)
        XCTAssertEqual(move.notation, "车九进一")
        XCTAssertEqual(move.from, "a9")
        XCTAssertEqual(move.to, "a8")
    }

    func testRedRookHorizontalMoveUsesDestinationFile() throws {
        let fen = "4k4/9/9/9/9/9/9/9/9/R3K4 w - - 0 1"
        let move = try XiangqiMoveNotationFormatter.format(uciMove: "a9b9", fen: fen)
        XCTAssertEqual(move.notation, "车九平八")
    }

    func testBlackRookForwardMove() throws {
        let fen = "r3k4/9/9/9/9/9/9/9/9/4K4 b - - 0 1"
        let move = try XiangqiMoveNotationFormatter.format(uciMove: "a0a1", fen: fen)
        XCTAssertEqual(move.notation, "车一进一")
    }

    func testSameFileRooksUseFrontAndRearNotation() throws {
        let fen = "4k4/9/9/9/R8/9/9/9/9/R3K4 w - - 0 1"
        let move = try XiangqiMoveNotationFormatter.format(uciMove: "a4a3", fen: fen)
        XCTAssertEqual(move.notation, "前车进一")
    }

    func testRedPawnForwardMove() throws {
        let fen = "4k4/9/9/9/9/4P4/9/9/9/4K4 w - - 0 1"
        let move = try XiangqiMoveNotationFormatter.format(uciMove: "e5e4", fen: fen)
        XCTAssertEqual(move.notation, "兵五进一")
    }

    func testRedPawnCannotMoveBackward() {
        let fen = "4k4/9/9/9/9/4P4/9/9/9/4K4 w - - 0 1"
        XCTAssertThrowsError(try XiangqiMoveNotationFormatter.format(uciMove: "e5e6", fen: fen))
    }
    func testRejectsMoveForWrongSide() {
        let fen = "4k4/9/9/9/9/9/9/9/9/R3K4 b - - 0 1"
        XCTAssertThrowsError(try XiangqiMoveNotationFormatter.format(uciMove: "a9a8", fen: fen))
    }

    func testRejectsOwnPieceAtDestination() {
        let fen = "4k4/9/9/9/9/9/9/9/9/R3K4 w - - 0 1"
        XCTAssertThrowsError(try XiangqiMoveNotationFormatter.format(uciMove: "a9e9", fen: fen))
    }

    func testRejectsMalformedCoordinates() {
        let fen = "4k4/9/9/9/9/9/9/9/9/R3K4 w - - 0 1"
        XCTAssertThrowsError(try XiangqiMoveNotationFormatter.format(uciMove: "z9a8", fen: fen))
    }
}
