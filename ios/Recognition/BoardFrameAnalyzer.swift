import Foundation
import Vision
import UIKit

struct XiangqiRecognitionResult {
    let fen: String?
    let boardBounds: CGRect?
    let recognizedPieces: [String]
    let warnings: [String]
}

final class BoardFrameAnalyzer {
    private let pieceMap: [String: Character] = [
        "车": "r", "車": "r",
        "马": "n", "馬": "n",
        "象": "b", "相": "b",
        "士": "a", "仕": "a",
        "将": "k", "將": "k", "帅": "k", "帥": "k",
        "炮": "c", "砲": "c",
        "卒": "p", "兵": "p"
    ]

    /// Detects a likely board rectangle, then OCRs Chinese piece glyphs.
    /// This is an initial recognizer, not a production-grade classifier.
    func analyze(_ image: UIImage, sideToMove: Character = "w") async -> XiangqiRecognitionResult {
        guard let cgImage = image.cgImage else {
            return .init(fen: nil, boardBounds: nil, recognizedPieces: [], warnings: ["无法读取图像像素"])
        }

        do {
            let boardBounds = try await detectBoard(in: cgImage)
            guard let boardBounds else {
                return .init(fen: nil, boardBounds: nil, recognizedPieces: [], warnings: [
                    "未能可靠定位棋盘边界。请使用完整、清晰且棋盘未被遮挡的画面。"
                ])
            }

            let observations = try await recognizeText(in: cgImage)
            var squares = Array<Character?>(repeating: nil, count: 90)
            var recognized: [String] = []
            var warnings: [String] = []

            for observation in observations {
                guard let candidate = observation.topCandidates(3).first else { continue }
                let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let piece = text.compactMap({ pieceMap[String($0)] }).first else { continue }

                let box = observation.boundingBox
                let centerX = box.midX
                let centerY = box.midY
                guard boardBounds.contains(CGPoint(x: centerX, y: centerY)) else { continue }

                let col = Int(round((centerX - boardBounds.minX) / boardBounds.width * 8))
                let row = Int(round((boardBounds.maxY - centerY) / boardBounds.height * 9))
                guard (0...8).contains(col), (0...9).contains(row) else { continue }

                // OCR supplies the piece type. Color is deliberately not guessed yet:
                // assigning red/black from text alone would silently corrupt the FEN.
                let index = row * 9 + col
                if squares[index] != nil {
                    warnings.append("第 \(row + 1) 行第 \(col + 1) 列出现重复识别，需复核。")
                    continue
                }
                squares[index] = piece
                recognized.append("\(text)@\(row + 1),\(col + 1)")
            }

            if recognized.isEmpty {
                warnings.append("已定位棋盘，但没有识别到可信的中文棋子文字。")
            } else {
                warnings.append("当前版本尚未可靠区分红黑棋子，因此暂不输出可用于引擎的 FEN。")
            }

            return .init(
                fen: nil,
                boardBounds: boardBounds,
                recognizedPieces: recognized,
                warnings: warnings
            )
        } catch {
            return .init(
                fen: nil,
                boardBounds: nil,
                recognizedPieces: [],
                warnings: ["图像分析失败：\(error.localizedDescription)"]
            )
        }
    }

    private func detectBoard(in image: CGImage) async throws -> CGRect? {
        try await withCheckedThrowingContinuation { continuation in
            let request = VNDetectRectanglesRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                let candidates = (request.results as? [VNRectangleObservation]) ?? []
                // Xiangqi board outer ratio is roughly 8:9. Keep the largest plausible rectangle.
                let plausible = candidates.filter {
                    let ratio = $0.boundingBox.width / max($0.boundingBox.height, 0.001)
                    return ratio > 0.58 && ratio < 1.18 && $0.confidence >= 0.35
                }
                let best = plausible.max { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height }
                continuation.resume(returning: best?.boundingBox)
            }
            request.minimumConfidence = 0.3
            request.minimumAspectRatio = 0.55
            request.maximumAspectRatio = 1.2
            request.minimumSize = 0.2
            request.maximumObservations = 12
            do {
                try VNImageRequestHandler(cgImage: image).perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    private func recognizeText(in image: CGImage) async throws -> [VNRecognizedTextObservation] {
        try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: (request.results as? [VNRecognizedTextObservation]) ?? [])
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
            request.minimumTextHeight = 0.008
            do {
                try VNImageRequestHandler(cgImage: image).perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}
