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
    private let detector: BoardQuadrilateralDetector
    private let ciContext: CIContext
    private let callbackQueue: DispatchQueue

    init(
        classifier: PieceClassifier = .shared,
        stabilityTracker: BoardStabilityTracker = BoardStabilityTracker(),
        detector: BoardQuadrilateralDetector = BoardQuadrilateralDetector(),
        ciContext: CIContext = CIContext(options: [.useSoftwareRenderer: false]),
        callbackQueue: DispatchQueue = .main
    ) {
        self.classifier = classifier
        self.stabilityTracker = stabilityTracker
        self.detector = detector
        self.ciContext = ciContext
        self.callbackQueue = callbackQueue
    }

    /// End-to-end first pass: detect a board candidate, rectify its
    /// perspective, then classify the 90 intersections. Detection is
    /// heuristic; callers should provide calibrated corners if it fails.
    func detectAndRecognize(
        image: CIImage,
        sideToMove: String,
        completion: @escaping (Result<BoardRecognitionResult, Error>) -> Void
    ) {
        detector.detect(in: image) { [weak self] detection in
            guard let self else { return }
            switch detection {
            case .success(let observation):
                do {
                    let rectified = try BoardImageGeometry.rectify(image: image, observation: observation)
                    self.recognize(rectifiedBoard: rectified, sideToMove: sideToMove, completion: completion)
                } catch {
                    self.stabilityTracker.ingestFailure()
                    self.callbackQueue.async { completion(.failure(error)) }
                }
            case .failure(let error):
                self.stabilityTracker.ingestFailure()
                self.callbackQueue.async { completion(.failure(error)) }
            }
        }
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
            guard let cgImage = ciContext.createCGImage(
                normalizedBoard,
                from: normalizedBoard.extent.integral
            ) else {
                throw PieceClassifierError.invalidCrop
            }

            let job = RecognitionJob(
                image: cgImage,
                crops: crops,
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
    private let image: CGImage
    private let crops: [CGRect]
    private let sideToMove: String
    private let classifier: PieceClassifier
    private let stabilityTracker: BoardStabilityTracker
    private let callbackQueue: DispatchQueue
    private let completion: (Result<BoardRecognitionResult, Error>) -> Void

    private var index = 0
    private var squares: [PieceClassification] = []
    private var finished = false

    init(
        image: CGImage,
        crops: [CGRect],
        sideToMove: String,
        classifier: PieceClassifier,
        stabilityTracker: BoardStabilityTracker,
        callbackQueue: DispatchQueue,
        completion: @escaping (Result<BoardRecognitionResult, Error>) -> Void
    ) {
        self.image = image
        self.crops = crops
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
        classifier.classify(image: image, cropRect: crops[currentIndex]) { [weak self] result in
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
