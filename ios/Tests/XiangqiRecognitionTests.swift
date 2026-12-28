import XCTest
import CoreImage
@testable import XiangqiAssistant

final class XiangqiRecognitionTests: XCTestCase {
    private func emptyBoard() -> [PieceClassification?] {
        Array(repeating: Optional(PieceClassification(label: .empty, confidence: 1)), count: 90)
    }

    private func standardKingsBoard() -> [PieceClassification?] {
        var squares = emptyBoard()
        squares[4] = PieceClassification(label: .blackK, confidence: 1)
        squares[85] = PieceClassification(label: .redK, confidence: 1)
        return squares
    }

    func testFENBuilderCreatesSixFieldFEN() throws {
        let fen = try XiangqiBoardFENBuilder.makeFEN(
            squares: standardKingsBoard(),
            sideToMove: "w"
        )
        XCTAssertEqual(fen, "4k4/9/9/9/9/9/9/9/9/4K4 w - - 0 1")
        XCTAssertEqual(fen.split(separator: " ").count, 6)
    }

    func testFENBuilderRejectsWrongSquareCount() {
        XCTAssertThrowsError(
            try XiangqiBoardFENBuilder.makeFEN(squares: [], sideToMove: "w")
        )
    }

    func testFENBuilderRejectsUnknownSquareInsteadOfTreatingItAsEmpty() {
        var squares = standardKingsBoard()
        squares[40] = nil
        XCTAssertThrowsError(
            try XiangqiBoardFENBuilder.makeFEN(squares: squares, sideToMove: "w")
        )
    }

    func testFENBuilderRejectsInvalidSideToMove() {
        XCTAssertThrowsError(
            try XiangqiBoardFENBuilder.makeFEN(squares: standardKingsBoard(), sideToMove: "red")
        )
    }

    func testFENBuilderRejectsKingOutsidePalace() {
        var squares = standardKingsBoard()
        squares[76] = squares[85]
        squares[85] = PieceClassification(label: .empty, confidence: 1)
        XCTAssertThrowsError(
            try XiangqiBoardFENBuilder.makeFEN(squares: squares, sideToMove: "w")
        )
    }

    func testFENBuilderRejectsExcessiveMaterial() {
        var squares = standardKingsBoard()
        for index in [0, 1, 2] {
            squares[index] = PieceClassification(label: .redR, confidence: 1)
        }
        XCTAssertThrowsError(
            try XiangqiBoardFENBuilder.makeFEN(squares: squares, sideToMove: "w")
        )
    }

    func testStabilityTrackerPublishesOnlyAfterRequiredMatches() {
        let tracker = BoardStabilityTracker(requiredMatches: 3)
        let fen = "4k4/9/9/9/9/9/9/9/9/4K4 w - - 0 1"

        XCTAssertNil(tracker.ingest(validFEN: fen))
        XCTAssertNil(tracker.ingest(validFEN: fen))
        let first = tracker.ingest(validFEN: fen)
        XCTAssertEqual(first?.fen, fen)
        XCTAssertEqual(first?.isNewPosition, true)

        let unchanged = tracker.ingest(validFEN: fen)
        XCTAssertEqual(unchanged?.isNewPosition, false)
    }

    func testStabilityTrackerResetsCandidateAfterFailure() {
        let tracker = BoardStabilityTracker(requiredMatches: 3)
        let fen = "4k4/9/9/9/9/9/9/9/9/4K4 w - - 0 1"

        XCTAssertNil(tracker.ingest(validFEN: fen))
        tracker.ingestFailure()
        XCTAssertNil(tracker.ingest(validFEN: fen))
        XCTAssertNil(tracker.ingest(validFEN: fen))
        XCTAssertNotNil(tracker.ingest(validFEN: fen))
    }

    func testIntersectionCropsStayInsideImageBounds() throws {
        let image = CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 800, height: 900))
        let crops = try BoardImageGeometry.allIntersectionCrops(in: image)

        XCTAssertEqual(crops.count, 90)
        for crop in crops {
            XCTAssertGreaterThanOrEqual(crop.minX, image.extent.minX)
            XCTAssertGreaterThanOrEqual(crop.minY, image.extent.minY)
            XCTAssertLessThanOrEqual(crop.maxX, image.extent.maxX)
            XCTAssertLessThanOrEqual(crop.maxY, image.extent.maxY)
            XCTAssertGreaterThanOrEqual(crop.width, 2)
            XCTAssertGreaterThanOrEqual(crop.height, 2)
        }
    }

    func testQuadrilateralRejectsCrossedCorners() {
        XCTAssertThrowsError(
            try BoardQuadrilateral(
                topLeft: CGPoint(x: 0.1, y: 0.9),
                topRight: CGPoint(x: 0.9, y: 0.1),
                bottomRight: CGPoint(x: 0.9, y: 0.9),
                bottomLeft: CGPoint(x: 0.1, y: 0.1)
            )
        )
    }
}
