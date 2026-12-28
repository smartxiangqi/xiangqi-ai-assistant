import Combine
import Foundation
import SwiftUI
import UIKit

private struct XiangqiFrameMetadata: Decodable {
    let timestamp: TimeInterval
    let width: Int
    let height: Int
    let frame: Int
}

@MainActor
final class FrameInbox: ObservableObject {
    @Published private(set) var latestImage: UIImage?
    @Published private(set) var frameRevision = UUID()
    @Published private(set) var broadcastStatus = "未开始屏幕广播"
    @Published private(set) var lastFrameDate: Date?
    @Published private(set) var errorMessage: String?

    private var timer: Timer?
    private var lastSeenFrame = -1

    /// Poll only while the app is visible. The frame number in the atomic metadata
    /// file is more reliable than filesystem modification time for rapid updates.
    func start(pollInterval: TimeInterval = 0.35) {
        stop()
        refreshStatus()

        let interval = min(max(pollInterval, 0.1), 2.0)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.readLatestFrameIfChanged()
            }
        }
        timer?.tolerance = min(0.08, interval / 4)
        readLatestFrameIfChanged()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func refreshStatus() {
        broadcastStatus = XiangqiAppGroup.defaults?.string(forKey: "broadcastStatus")
            ?? "未开始屏幕广播"
    }

    private func readLatestFrameIfChanged() {
        refreshStatus()

        guard let frameURL = XiangqiAppGroup.frameURL,
              let metadataURL = XiangqiAppGroup.metadataURL else {
            errorMessage = "App Group 未配置。请检查主 App 与广播扩展的权限和组 ID。"
            return
        }

        do {
            // SampleHandler writes the JPEG first and then atomically replaces metadata.
            // A newer metadata frame number therefore signals a completed new frame.
            let metadataData = try Data(contentsOf: metadataURL, options: [.mappedIfSafe])
            let metadata = try JSONDecoder().decode(
                XiangqiFrameMetadata.self,
                from: metadataData
            )
            guard metadata.frame > lastSeenFrame else { return }

            let imageData = try Data(contentsOf: frameURL, options: [.mappedIfSafe])
            guard let image = UIImage(data: imageData) else {
                errorMessage = "最新广播帧不是有效图片。"
                return
            }

            lastSeenFrame = metadata.frame
            lastFrameDate = Date(timeIntervalSince1970: metadata.timestamp)
            latestImage = image
            frameRevision = UUID()
            errorMessage = nil
        } catch {
            // Missing metadata/image is normal before the first complete broadcast frame.
            let nsError = error as NSError
            if nsError.code != NSFileReadNoSuchFileError {
                errorMessage = "读取广播帧失败：\(error.localizedDescription)"
            }
        }
    }

    deinit {
        timer?.invalidate()
    }
}
