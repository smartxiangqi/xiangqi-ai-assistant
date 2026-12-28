import CoreImage
import Foundation

enum BoardFrameServiceError: LocalizedError {
    case frameAlreadyProcessing

    var errorDescription: String? {
        switch self {
        case .frameAlreadyProcessing:
            return "上一帧棋盘仍在识别，已跳过当前帧。"
        }
    }
}

/// Connects screen frames to board detection, perspective correction and
/// piece classification. The caller supplies side-to-move from a trusted
/// game-state source; this service never guesses it.
final class BoardFrameRecognitionService {
    private let detector: BoardQuadrilateralDetector
    private let pipeline: BoardRecognitionPipeline
    private let stabilityTracker: BoardStabilityTracker
    private let callbackQueue: DispatchQueue
    private let lock = NSLock()
    private var isProcessing = false

    init(
        detector: BoardQuadrilateralDetector = BoardQuadrilateralDetector(),
        classifier: PieceClassifier = .shared,
        stabilityTracker: BoardStabilityTracker = BoardStabilityTracker(requiredMatches: 3),
        callbackQueue: DispatchQueue = .main
    ) {
        self.detector = detector
        self.stabilityTracker = stabilityTracker
        self.callbackQueue = callbackQueue
        self.pipeline = BoardRecognitionPipeline(
            classifier: classifier,
            stabilityTracker: stabilityTracker,
            callbackQueue: callbackQueue
        )
    }

    /// Call for each captured frame. Frames arriving while another frame is
    /// being processed are dropped, preventing an unbounded recognition queue.
    func recognize(
        frame: CIImage,
        sideToMove: String,
        completion: @escaping (Result<BoardRecognitionResult, Error>) -> Void
    ) {
        lock.lock()
        guard !isProcessing else {
            lock.unlock()
            callbackQueue.async {
                completion(.failure(BoardFrameServiceError.frameAlreadyProcessing))
            }
            return
        }
        isProcessing = true
        lock.unlock()

        detector.detect(in: frame) { [weak self] detectionResult in
            guard let self else { return }
            switch detectionResult {
            case .success(let observation):
                do {
                    let board = try BoardImageGeometry.rectify(
                        image: frame,
                        observation: observation
                    )
                    self.pipeline.recognize(
                        rectifiedBoard: board,
                        sideToMove: sideToMove
                    ) { result in
                        self.releaseFrame()
                        completion(result)
                    }
                } catch {
                    self.stabilityTracker.ingestFailure()
                    self.releaseFrame()
                    self.callbackQueue.async { completion(.failure(error)) }
                }

            case .failure(let error):
                self.stabilityTracker.ingestFailure()
                self.releaseFrame()
                self.callbackQueue.async { completion(.failure(error)) }
            }
        }
    }

    func resetForNewGame() {
        stabilityTracker.reset()
    }

    private func releaseFrame() {
        lock.lock()
        isProcessing = false
        lock.unlock()
    }
}
