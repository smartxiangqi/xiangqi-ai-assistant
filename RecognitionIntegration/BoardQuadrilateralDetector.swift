import CoreImage
import Vision
import Foundation

enum BoardDetectionError: LocalizedError {
    case noBoardFound

    var errorDescription: String? {
        switch self {
        case .noBoardFound:
            return "没有找到可信的棋盘四边形，请调整屏幕画面或手动校准棋盘。"
        }
    }
}

/// Heuristic first-pass detector for common Xiangqi app layouts.
/// It does not guarantee detection on every theme or screen recording.
final class BoardQuadrilateralDetector {
    struct Configuration {
        var minimumConfidence: Float = 0.45
        var minimumSize: Float = 0.18
        var minimumAspectRatio: Float = 0.62
        var maximumAspectRatio: Float = 1.18
        var expectedAspectRatio: CGFloat = 8.0 / 9.0
        var maximumObservations = 20
    }

    private let configuration: Configuration

    init(configuration: Configuration = Configuration()) {
        self.configuration = configuration
    }

    func detect(
        in image: CIImage,
        completion: @escaping (Result<VNRectangleObservation, Error>) -> Void
    ) {
        let request = VNDetectRectanglesRequest()
        request.minimumConfidence = configuration.minimumConfidence
        request.minimumSize = configuration.minimumSize
        request.minimumAspectRatio = configuration.minimumAspectRatio
        request.maximumAspectRatio = configuration.maximumAspectRatio
        request.quadratureTolerance = 25
        request.maximumObservations = configuration.maximumObservations

        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try handler.perform([request])
                let candidates = (request.results ?? []).filter {
                    $0.confidence >= self.configuration.minimumConfidence
                }

                guard let best = candidates.max(by: {
                    self.score($0) < self.score($1)
                }) else {
                    completion(.failure(BoardDetectionError.noBoardFound))
                    return
                }
                completion(.success(best))
            } catch {
                completion(.failure(error))
            }
        }
    }

    private func score(_ observation: VNRectangleObservation) -> CGFloat {
        let box = observation.boundingBox
        guard box.height > 0 else { return 0 }

        let ratio = box.width / box.height
        let ratioError = abs(ratio - configuration.expectedAspectRatio)
        let ratioScore = max(0, 1 - ratioError / configuration.expectedAspectRatio)
        let areaScore = min(1, box.width * box.height / 0.45)

        // Confidence dominates; area and expected 8:9 geometry break ties.
        return CGFloat(observation.confidence) * 0.65
            + areaScore * 0.20
            + ratioScore * 0.15
    }
}
