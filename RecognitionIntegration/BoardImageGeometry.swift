import CoreImage
import CoreGraphics
import Vision
import Foundation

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
        filter.setValue(CIVector(cgPoint: imagePoint(observation.topLeft)),
                        forKey: "inputTopLeft")
        filter.setValue(CIVector(cgPoint: imagePoint(observation.topRight)),
                        forKey: "inputTopRight")
        filter.setValue(CIVector(cgPoint: imagePoint(observation.bottomRight)),
                        forKey: "inputBottomRight")
        filter.setValue(CIVector(cgPoint: imagePoint(observation.bottomLeft)),
                        forKey: "inputBottomLeft")

        guard let corrected = filter.outputImage else {
            throw BoardGeometryError.perspectiveCorrectionUnavailable
        }

        let correctedExtent = corrected.extent.integral
        guard correctedExtent.width > 0, correctedExtent.height > 0 else {
            throw BoardGeometryError.invalidBoardExtent
        }
        return corrected.cropped(to: correctedExtent)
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

        guard !rect.isNull, !rect.isEmpty else {
            throw BoardGeometryError.invalidIntersection(row: row, column: column)
        }
        return rect.integral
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
