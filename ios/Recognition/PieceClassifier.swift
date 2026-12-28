import CoreML
import Vision
import CoreGraphics
import Foundation

/// Labels must exactly match the folder names used by the training dataset.
enum XiangqiPieceLabel: String, CaseIterable {
    case empty
    case redR = "red_r"
    case redN = "red_n"
    case redB = "red_b"
    case redA = "red_a"
    case redK = "red_k"
    case redC = "red_c"
    case redP = "red_p"
    case blackR = "black_r"
    case blackN = "black_n"
    case blackB = "black_b"
    case blackA = "black_a"
    case blackK = "black_k"
    case blackC = "black_c"
    case blackP = "black_p"

    /// FEN piece character. Empty squares are represented by nil.
    var fenCharacter: Character? {
        switch self {
        case .empty: return nil
        case .redR: return "R"
        case .redN: return "N"
        case .redB: return "B"
        case .redA: return "A"
        case .redK: return "K"
        case .redC: return "C"
        case .redP: return "P"
        case .blackR: return "r"
        case .blackN: return "n"
        case .blackB: return "b"
        case .blackA: return "a"
        case .blackK: return "k"
        case .blackC: return "c"
        case .blackP: return "p"
        }
    }
}

struct PieceClassification {
    let label: XiangqiPieceLabel
    let confidence: Float
}

enum PieceClassifierError: LocalizedError {
    case modelNotFound
    case modelLoadFailed(String)
    case invalidCrop
    case noClassification
    case unknownLabel(String)
    case lowConfidence(Float)

    var errorDescription: String? {
        switch self {
        case .modelNotFound:
            return "未找到 PieceClassifier.mlmodel。"
        case .modelLoadFailed(let reason):
            return "棋子模型加载失败：\(reason)"
        case .invalidCrop:
            return "棋子图像裁剪区域无效。"
        case .noClassification:
            return "模型没有返回分类结果。"
        case .unknownLabel(let label):
            return "模型返回了未定义标签：\(label)"
        case .lowConfidence(let confidence):
            return "棋子识别置信度过低：\(confidence)。"
        }
    }
}

/// Runtime wrapper. Add the trained PieceClassifier.mlmodel to the app or
/// broadcast-extension target. This implementation loads MLModel dynamically;
/// it does not depend on Xcode-generated model classes.
final class PieceClassifier {
    static let shared = PieceClassifier()

    private let queue = DispatchQueue(label: "xiangqi.piece-classifier", qos: .userInitiated)
    private var visionModel: VNCoreMLModel?
    private(set) var loadError: Error?

    private init() {
        load()
    }

    private func load() {
        do {
            guard let url = Bundle.main.url(forResource: "PieceClassifier", withExtension: "mlmodelc")
                    ?? Bundle.main.url(forResource: "PieceClassifier", withExtension: "mlmodel") else {
                throw PieceClassifierError.modelNotFound
            }
            let configuration = MLModelConfiguration()
            configuration.computeUnits = .all
            let model = try MLModel(contentsOf: url, configuration: configuration)
            visionModel = try VNCoreMLModel(for: model)
        } catch {
            loadError = PieceClassifierError.modelLoadFailed(error.localizedDescription)
            visionModel = nil
        }
    }

    func classify(
        image: CGImage,
        cropRect: CGRect,
        minimumConfidence: Float = 0.70,
        completion: @escaping (Result<PieceClassification, Error>) -> Void
    ) {
        queue.async {
            guard let model = self.visionModel else {
                completion(.failure(self.loadError ?? PieceClassifierError.modelNotFound))
                return
            }

            let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            let rect = cropRect.integral.intersection(bounds)
            guard !rect.isNull, !rect.isEmpty,
                  let crop = image.cropping(to: rect) else {
                completion(.failure(PieceClassifierError.invalidCrop))
                return
            }

            let request = VNCoreMLRequest(model: model)
            request.imageCropAndScaleOption = .centerCrop
            let handler = VNImageRequestHandler(cgImage: crop, options: [:])

            do {
                try handler.perform([request])
                guard let top = (request.results as? [VNClassificationObservation])?.first else {
                    throw PieceClassifierError.noClassification
                }
                guard let label = XiangqiPieceLabel(rawValue: top.identifier) else {
                    throw PieceClassifierError.unknownLabel(top.identifier)
                }
                guard top.confidence >= minimumConfidence else {
                    throw PieceClassifierError.lowConfidence(top.confidence)
                }

                completion(.success(PieceClassification(label: label, confidence: top.confidence)))
            } catch {
                completion(.failure(error))
            }
        }
    }
}
