import CoreImage
import Foundation

enum BoardFrameServiceError: LocalizedError {
    case frameAlreadyProcessing
    var errorDescription: String? {
        switch self { case .frameAlreadyProcessing: return "上一帧棋盘仍在识别，已跳过当前帧。" }
    }
}

/// Manual corners, when supplied, take priority over automatic detection.
final class BoardFrameRecognitionService {
    private let detector: BoardQuadrilateralDetector
    private let pipeline: BoardRecognitionPipeline
    private let stabilityTracker: BoardStabilityTracker
    private let callbackQueue: DispatchQueue
    private let lock = NSLock()
    private var isProcessing = false

    init(detector: BoardQuadrilateralDetector = BoardQuadrilateralDetector(),
         classifier: PieceClassifier = .shared,
         stabilityTracker: BoardStabilityTracker = BoardStabilityTracker(requiredMatches: 3),
         callbackQueue: DispatchQueue = .main) {
        self.detector = detector
        self.stabilityTracker = stabilityTracker
        self.callbackQueue = callbackQueue
        self.pipeline = BoardRecognitionPipeline(classifier: classifier, stabilityTracker: stabilityTracker, callbackQueue: callbackQueue)
    }

    /// manualCorners use normalized Vision coordinates and override detection.
    func recognize(frame: CIImage, sideToMove: String, manualCorners: BoardQuadrilateral? = nil, redAtBottom: Bool = true,
                   completion: @escaping (Result<BoardRecognitionResult, Error>) -> Void) {
        lock.lock()
        guard !isProcessing else {
            lock.unlock()
            callbackQueue.async { completion(.failure(BoardFrameServiceError.frameAlreadyProcessing)) }
            return
        }
        isProcessing = true
        lock.unlock()

        if let manualCorners {
            process(frame: frame, corners: manualCorners, sideToMove: sideToMove, redAtBottom: redAtBottom, completion: completion)
            return
        }

        detector.detect(in: frame) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let observation):
                do {
                    let corners = try BoardQuadrilateral(observation: observation)
                    self.process(frame: frame, corners: corners, sideToMove: sideToMove, redAtBottom: redAtBottom, completion: completion)
                } catch { self.fail(error, completion: completion) }
            case .failure(let error): self.fail(error, completion: completion)
            }
        }
    }

    func resetForNewGame() { stabilityTracker.reset() }

    private func process(frame: CIImage, corners: BoardQuadrilateral, sideToMove: String, redAtBottom: Bool,
                         completion: @escaping (Result<BoardRecognitionResult, Error>) -> Void) {
        do {
            let board = try BoardImageGeometry.rectify(image: frame, quadrilateral: corners, redAtBottom: redAtBottom)
            pipeline.recognize(rectifiedBoard: board, sideToMove: sideToMove) { [weak self] result in
                self?.releaseFrame()
                completion(result)
            }
        } catch { fail(error, completion: completion) }
    }

    private func fail(_ error: Error, completion: @escaping (Result<BoardRecognitionResult, Error>) -> Void) {
        stabilityTracker.ingestFailure()
        releaseFrame()
        callbackQueue.async { completion(.failure(error)) }
    }

    private func releaseFrame() { lock.lock(); isProcessing = false; lock.unlock() }
}