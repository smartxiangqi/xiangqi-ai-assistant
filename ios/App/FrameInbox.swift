import Combine
import Foundation
import SwiftUI
import UIKit

@MainActor
final class FrameInbox: ObservableObject {
    @Published private(set) var latestImage: UIImage?
    @Published private(set) var frameRevision = UUID()
    @Published private(set) var broadcastStatus = "未开始屏幕广播"
    @Published private(set) var lastFrameDate: Date?
    @Published private(set) var errorMessage: String?

    private var timer: Timer?
    private var lastSeenTimestamp: TimeInterval = 0

    /// Call while the app is visible. Stop polling when the app leaves the foreground.
    func start(pollInterval: TimeInterval = 0.35) {
        stop()
        refreshStatus()
        timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.readLatestFrameIfChanged() }
        }
        timer?.tolerance = 0.08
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
        guard let url = XiangqiAppGroup.frameURL else {
            errorMessage = "App Group 未配置。请检查主 App 与广播扩展的权限和组 ID。"
            return
        }

        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard let modified = attributes[.modificationDate] as? Date else { return }
            let timestamp = modified.timeIntervalSince1970
            guard timestamp > lastSeenTimestamp else { return }

            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
            guard let image = UIImage(data: data) else {
                errorMessage = "最新帧不是有效图片。"
                return
            }

            lastSeenTimestamp = timestamp
            lastFrameDate = modified
            latestImage = image
            frameRevision = UUID()
            errorMessage = nil
        } catch {
            // A missing file is normal before the first broadcast frame arrives.
            if (error as NSError).code != NSFileReadNoSuchFileError {
                errorMessage = error.localizedDescription
            }
        }
    }

    deinit {
        timer?.invalidate()
    }
}
