import CoreImage
import CoreGraphics
import Vision
import Foundation


/// Four corners in Vision normalized coordinates (origin at lower-left).
/// The points must be ordered around the board, not crossed.
struct BoardQuadrilateral {
    let topLeft: CGPoint
    let topRight: CGPoint
    let bottomRight: CGPoint
    let bottomLeft: CGPoint

    init(
        topLeft: CGPoint,
        topRight: CGPoint,
        bottomRight: CGPoint,
        bottomLeft: CGPoint
    ) throws {
        let points = [topLeft, topRight, bottomRight, bottomLeft]
        guard points.allSatisfy({
            $0.x.isFinite && $0.y.isFinite &&
            (0...1).contains($0.x) && (0...1).contains($0.y)
        }) else {
            throw BoardGeometryError.invalidObservation
        }
        let area = abs(
            topLeft.x * topRight.y + topRight.x * bottomRight.y +
            bottomRight.x * bottomLeft.y + bottomLeft.x * topLeft.y -
            topLeft.y * topRight.x - topRight.y * bottomRight.x -
            bottomRight.y * bottomLeft.x - bottomLeft.y * topLeft.x
        ) / 2
        let crosses = (0..<4).map { index -> CGFloat in
            let a = points[index]
            let b = points[(index + 1) % 4]
            let c = points[(index + 2) % 4]
            return (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
        }
        let allPositive = crosses.allSatisfy { $0 > 0.0001 }
        let allNegative = crosses.allSatisfy { $0 < -0.0001 }
        guard area > 0.01, allPositive || allNegative else {
            throw BoardGeometryError.invalidObservation
        }

        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomRight = bottomRight
        self.bottomLeft = bottomLeft
    }

    init(observation: VNRectangleObservation) throws {
        try self.init(
            topLeft: observation.topLeft,
            topRight: observation.topRight,
            bottomRight: observation.bottomRight,
            bottomLeft: observation.bottomLeft
        )
    }
}

enum BoardGeometryError: LocalizedError {
    case invalidObservation
    case perspectiveCorrectionUnavailable
    case invalidBoardExtent
    case invalidIntersection(row: Int, column: Int)

    var errorDescription: String? {
        switch self {
        case .invalidObservation:
            return "没有检测到有效的棋盘四边形。"
        case .perspectiveCorrectionUnavailable:
            return "系统无法完成棋盘透视校正。"
        case .invalidBoardExtent:
            return "透视校正后的棋盘图像尺寸无效。"
        case .invalidIntersection(let row, let column):
            return "第\(row + 1)行、第\(column + 1)列的交叉点裁剪区域无效。"
        }
    }
}

/// Geometry helpers for a Xiangqi board after Vision has found its outer
/// quadrilateral. Vision points and CIImage coordinates both use a
/// lower-left origin; the conversion below also accounts for non-zero extents.
enum BoardImageGeometry {
    /// Rectifies the detected quadrilateral into a front-facing rectangle.
    /// The caller must run Vision on the same image orientation used here.
    static func rectify(
        image: CIImage,
        observation: VNRectangleObservation
    ) throws -> CIImage {
        try rectify(image: image, quadrilateral: BoardQuadrilateral(observation: observation))
    }

    static func rectify(
        image: CIImage,
        quadrilateral: BoardQuadrilateral,
        redAtBottom: Bool = true
    ) throws -> CIImage {
        let extent = image.extent.integral
        guard extent.width > 0, extent.height > 0 else {
            throw BoardGeometryError.invalidBoardExtent
        }

        func imagePoint(_ point: CGPoint) -> CGPoint {
            CGPoint(
                x: extent.minX + point.x * extent.width,
                y: extent.minY + point.y * extent.height
            )
        }

        guard let filter = CIFilter(name: "CIPerspectiveCorrection") else {
            throw BoardGeometryError.perspectiveCorrectionUnavailable
        }

        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgPoint: imagePoint(quadrilateral.topLeft)),
                        forKey: "inputTopLeft")
        filter.setValue(CIVector(cgPoint: imagePoint(quadrilateral.topRight)),
                        forKey: "inputTopRight")
        filter.setValue(CIVector(cgPoint: imagePoint(quadrilateral.bottomRight)),
                        forKey: "inputBottomRight")
        filter.setValue(CIVector(cgPoint: imagePoint(quadrilateral.bottomLeft)),
                        forKey: "inputBottomLeft")

        guard let corrected = filter.outputImage else {
            throw BoardGeometryError.perspectiveCorrectionUnavailable
        }

        let correctedExtent = corrected.extent.integral
        guard correctedExtent.width > 0, correctedExtent.height > 0 else {
            throw BoardGeometryError.invalidBoardExtent
        }
        let cropped = corrected.cropped(to: correctedExtent)
        guard !redAtBottom else { return cropped }
        // Rotate the corrected board by 180 degrees so FEN rank zero
        // consistently represents Black's back rank and Red remains at bottom.
        let rotated = cropped.oriented(forExifOrientation: 3)
        return rotated.cropped(to: rotated.extent.integral)
    }

    /// Returns a crop around one of the 90 line intersections (not square
    /// centers). The board image must already be perspective-corrected.
    /// Radius values are fractions of the distance between adjacent points.
    static func intersectionCrop(
        in rectifiedBoard: CIImage,
        row: Int,
        column: Int,
        horizontalRadius: CGFloat = 0.38,
        verticalRadius: CGFloat = 0.38
    ) throws -> CGRect {
        guard (0..<10).contains(row), (0..<9).contains(column),
              horizontalRadius > 0, horizontalRadius < 0.5,
              verticalRadius > 0, verticalRadius < 0.5 else {
            throw BoardGeometryError.invalidIntersection(row: row, column: column)
        }

        let extent = rectifiedBoard.extent
        guard extent.width > 0, extent.height > 0 else {
            throw BoardGeometryError.invalidBoardExtent
        }

        // Grid points span the full board width and height: 9 files × 10 ranks.
        let stepX = extent.width / 8.0
        let stepY = extent.height / 9.0
        let centerX = extent.minX + CGFloat(column) * stepX
        // Image row zero is visually at the top; CI coordinates grow upward.
        let centerY = extent.maxY - CGFloat(row) * stepY

        let rect = CGRect(
            x: centerX - horizontalRadius * stepX,
            y: centerY - verticalRadius * stepY,
            width: 2 * horizontalRadius * stepX,
            height: 2 * verticalRadius * stepY
        ).intersection(extent)

        // CGRect.integral rounds outward. Clip again so edge crops stay inside the image.
        let pixelAlignedRect = rect.integral.intersection(extent.integral)
        guard !pixelAlignedRect.isNull, !pixelAlignedRect.isEmpty,
              pixelAlignedRect.width >= 2, pixelAlignedRect.height >= 2 else {
            throw BoardGeometryError.invalidIntersection(row: row, column: column)
        }
        return pixelAlignedRect
    }

    /// Creates crops in FEN order: top-to-bottom, left-to-right.
    static func allIntersectionCrops(
        in rectifiedBoard: CIImage,
        horizontalRadius: CGFloat = 0.38,
        verticalRadius: CGFloat = 0.38
    ) throws -> [CGRect] {
        var crops: [CGRect] = []
        crops.reserveCapacity(90)

        for row in 0..<10 {
            for column in 0..<9 {
                crops.append(try intersectionCrop(
                    in: rectifiedBoard,
                    row: row,
                    column: column,
                    horizontalRadius: horizontalRadius,
                    verticalRadius: verticalRadius
                ))
            }
        }
        return crops
    }
}
