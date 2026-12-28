import ReplayKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers

final class SampleHandler: RPBroadcastSampleHandler {
    private let frameQueue = DispatchQueue(label: "xiangqi.broadcast.frame-writer", qos: .utility)
    private let stateLock = NSLock()
    private let ciContext = CIContext(options: [.cacheIntermediates: false])

    // These two values are accessed by ReplayKit's callback and frameQueue.
    // Protect them because the writer completes on a different queue.
    private var frameCount = 0
    private var isWritingFrame = false

    private let sampleEveryNFrames = 8
    private let maximumImageWidth: CGFloat = 1280

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        writeStatus("started")
    }

    override func broadcastPaused() {
        writeStatus("paused")
    }

    override func broadcastResumed() {
        writeStatus("resumed")
    }

    override func broadcastFinished() {
        writeStatus("finished")
    }

    override func processSampleBuffer(
        _ sampleBuffer: CMSampleBuffer,
        with sampleBufferType: RPSampleBufferType
    ) {
        guard sampleBufferType == .video,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        stateLock.lock()
        frameCount += 1
        let currentFrame = frameCount
        let shouldWrite = currentFrame % sampleEveryNFrames == 0 && !isWritingFrame
        if shouldWrite {
            isWritingFrame = true
        }
        stateLock.unlock()

        // Drop frames while a previous JPEG is being encoded/written.
        // This is intentional: the consumer needs the newest frame, not a backlog.
        guard shouldWrite else { return }

        let timestamp = Date().timeIntervalSince1970

        frameQueue.async { [weak self] in
            guard let self else { return }
            defer {
                self.stateLock.lock()
                self.isWritingFrame = false
                self.stateLock.unlock()
            }

            autoreleasepool {
                let source = CIImage(cvPixelBuffer: pixelBuffer)
                guard source.extent.width > 0 else {
                    self.writeStatus("invalid_frame_dimensions")
                    return
                }

                let scale = min(1.0, self.maximumImageWidth / source.extent.width)
                let scaled = scale < 1
                    ? source.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                    : source

                guard let cgImage = self.ciContext.createCGImage(scaled, from: scaled.extent),
                      let destination = XiangqiAppGroup.frameURL,
                      let container = XiangqiAppGroup.containerURL else {
                    self.writeStatus("app_group_or_image_error")
                    return
                }

                do {
                    try FileManager.default.createDirectory(
                        at: container,
                        withIntermediateDirectories: true
                    )

                    let data = NSMutableData()
                    guard let imageDestination = CGImageDestinationCreateWithData(
                        data,
                        UTType.jpeg.identifier as CFString,
                        1,
                        nil
                    ) else {
                        self.writeStatus("jpeg_encoder_error")
                        return
                    }

                    CGImageDestinationAddImage(
                        imageDestination,
                        cgImage,
                        [kCGImageDestinationLossyCompressionQuality: 0.62] as CFDictionary
                    )

                    guard CGImageDestinationFinalize(imageDestination) else {
                        self.writeStatus("jpeg_encode_failed")
                        return
                    }

                    // Atomic replacement prevents readers from seeing a partial JPEG.
                    try (data as Data).write(to: destination, options: .atomic)

                    let metadata: [String: Any] = [
                        "timestamp": timestamp,
                        "width": cgImage.width,
                        "height": cgImage.height,
                        "frame": currentFrame
                    ]
                    let metadataData = try JSONSerialization.data(
                        withJSONObject: metadata,
                        options: [.sortedKeys]
                    )
                    if let metadataURL = XiangqiAppGroup.metadataURL {
                        try metadataData.write(to: metadataURL, options: .atomic)
                    }

                    XiangqiAppGroup.defaults?.set(timestamp, forKey: "lastFrameTime")
                    XiangqiAppGroup.defaults?.set("frame_ready", forKey: "latestStatus")
                } catch {
                    self.writeStatus("write_failed: \(error.localizedDescription)")
                }
            }
        }
    }

    private func writeStatus(_ status: String) {
        XiangqiAppGroup.defaults?.set(status, forKey: "broadcastStatus")
    }
}
