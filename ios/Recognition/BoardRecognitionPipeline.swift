import CoreImage
import CoreGraphics
import Foundation

struct BoardRecognitionResult {
    let fen: String
    let squares: [PieceClassification]
    let shouldAnalyzeEngine: Bool
}

/// Runs classification in a controlled sequence. This intentionally avoids
/// launching 90 Vision requests at once, which can cause memory spikes in a
/// ReplayKit broadcast extension.
final class BoardRecognitionPipeline {
    private let classifier: PieceClassifier
    private let stabilityTracker: BoardStabilityTracker
    private let ciContext: CIContext
    private let callbackQueue: DispatchQueue

    init(
        classifier: PieceClassifier = .shared,
        stabilityTracker: BoardStabilityTracker = BoardStabilityTracker(),
        ciContext: CIContext = CIContext(options: [.useSoftwareRenderer: false]),
        callbackQueue: DispatchQueue = .main
    ) {
        self.classifier = classifier
        self.stabilityTracker = stabilityTracker
        self.ciContext = ciContext
        self.callbackQueue = callbackQueue
    }

    /// The supplied image must already be perspective-corrected and oriented
    /// with Red at the bottom / Black at the top. Side-to-move must come from
    /// a reliable game-state source; it is never guessed from the pixels.
    func recognize(
        rectifiedBoard: CIImage,
        sideToMove: String,
        completion: @escaping (Result<BoardRecognitionResult, Error>) -> Void
    ) {
        do {
            let sourceExtent = rectifiedBoard.extent.integral
            let normalizedBoard = rectifiedBoard
                .cropped(to: sourceExtent)
                .transformed(by: CGAffineTransform(
                    translationX: -sourceExtent.minX,
                    y: -sourceExtent.minY
                ))
            let crops = try BoardImageGeometry.allIntersectionCrops(in: normalizedBoard)
            let job = RecognitionJob(
                image: normalizedBoard,
                crops: crops,
                ciContext: ciContext,
                sideToMove: sideToMove,
                classifier: classifier,
                stabilityTracker: stabilityTracker,
                callbackQueue: callbackQueue,
                completion: completion
            )
            job.start()
        } catch {
            stabilityTracker.ingestFailure()
            callbackQueue.async { completion(.failure(error)) }
        }
    }

    func resetForNewGame() {
        stabilityTracker.reset()
    }
}

private final class RecognitionJob {
    private let queue = DispatchQueue(label: "xiangqi.board-recognition-job", qos: .userInitiated)
    private let image: CIImage
    private let crops: [CGRect]
    private let ciContext: CIContext
    private let sideToMove: String
    private let classifier: PieceClassifier
    private let stabilityTracker: BoardStabilityTracker
    private let callbackQueue: DispatchQueue
    private let completion: (Result<BoardRecognitionResult, Error>) -> Void

    private var index = 0
    private var squares: [PieceClassification] = []
    private var finished = false

    init(
        image: CIImage,
        crops: [CGRect],
        ciContext: CIContext,
        sideToMove: String,
        classifier: PieceClassifier,
        stabilityTracker: BoardStabilityTracker,
        callbackQueue: DispatchQueue,
        completion: @escaping (Result<BoardRecognitionResult, Error>) -> Void
    ) {
        self.image = image
        self.crops = crops
        self.ciContext = ciContext
        self.sideToMove = sideToMove
        self.classifier = classifier
        self.stabilityTracker = stabilityTracker
        self.callbackQueue = callbackQueue
        self.completion = completion
        self.squares.reserveCapacity(90)
    }

    func start() {
        queue.async { self.classifyNext() }
    }

    private func classifyNext() {
        guard !finished else { return }

        guard index < crops.count else {
            finishBoard()
            return
        }

        let currentIndex = index
        let cropRect = crops[currentIndex].integral
        let croppedImage = image.cropped(to: cropRect)
        guard let cropCGImage = ciContext.createCGImage(croppedImage, from: cropRect) else {
            fail(PieceClassifierError.invalidCrop)
            return
        }
        let localBounds = CGRect(x: 0, y: 0, width: cropCGImage.width, height: cropCGImage.height)
        classifier.classify(image: cropCGImage, cropRect: localBounds) { [weak self] result in
            guard let self else { return }
            self.queue.async {
                guard !self.finished else { return }

                switch result {
                case .success(let classification):
                    self.squares.append(classification)
                    self.index += 1
                    self.classifyNext()
                case .failure(let error):
                    self.fail(error)
                }
            }
        }
    }

    private func finishBoard() {
        do {
            let fen = try XiangqiBoardFENBuilder.makeFEN(
                squares: squares.map(Optional.some),
                sideToMove: sideToMove
            )

            switch stabilityTracker.ingestDecision(validFEN: fen) {
            case .warmingUp:
                finish(.failure(BoardRecognitionPipelineError.positionNotStable))
            case .newPosition(let stableFEN):
                finish(.success(BoardRecognitionResult(fen: stableFEN, squares: squares, shouldAnalyzeEngine: true)))
            case .unchanged(let stableFEN):
                finish(.success(BoardRecognitionResult(fen: stableFEN, squares: squares, shouldAnalyzeEngine: false)))
            }
        } catch {
            stabilityTracker.ingestFailure()
            finish(.failure(error))
        }
    }

    private func fail(_ error: Error) {
        stabilityTracker.ingestFailure()
        finish(.failure(error))
    }

    private func finish(_ result: Result<BoardRecognitionResult, Error>) {
        guard !finished else { return }
        finished = true
        callbackQueue.async { self.completion(result) }
    }
}

enum BoardRecognitionPipelineError: LocalizedError {
    case positionNotStable

    var errorDescription: String? {
        switch self {
        case .positionNotStable:
            return "棋盘位置尚未连续稳定，等待下一帧确认。"
        }
    }
}
