import Foundation

enum XiangqiAppGroup {
    /// TODO: Replace with the exact App Group enabled for BOTH app and broadcast extension.
    static let identifier = "group.com.example.xiangqiassistant"
    static let frameFileName = "latest-frame.jpg"
    static let metadataFileName = "latest-frame.json"

    static var containerURL: URL? {
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: identifier
        )
    }

    static var frameURL: URL? {
        containerURL?.appendingPathComponent(frameFileName, isDirectory: false)
    }

    static var metadataURL: URL? {
        containerURL?.appendingPathComponent(metadataFileName, isDirectory: false)
    }

    static var defaults: UserDefaults? {
        UserDefaults(suiteName: identifier)
    }
}
