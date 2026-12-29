import Foundation

/// In-process UCI transport backed by the C++ Pikafish bridge.
/// Add a properly licensed NNUE file named PikafishNetwork.nnue to the app bundle.
final class PikafishNativeTransport: PikafishTransport {
    private let networkURL: URL
    private var handle: PikaEngineHandle?

    init(networkURL: URL) {
        self.networkURL = networkURL
    }

    func start() throws {
        guard handle == nil else { return }
        guard FileManager.default.fileExists(atPath: networkURL.path) else {
            throw XiangqiEngineError.engineExited("找不到 NNUE 网络文件。")
        }

        let created = networkURL.path.withCString { path in
            pika_engine_create(path)
        }
        guard let created else {
            throw XiangqiEngineError.engineExited("原生引擎启动失败，请检查 NNUE 文件和引擎构建。")
        }
        handle = created
    }

    func writeLine(_ line: String) throws {
        guard let handle else { throw XiangqiEngineError.engineExited("引擎尚未启动。") }
        let accepted = line.withCString { value in
            pika_engine_write_line(handle, value)
        }
        guard accepted == 1 else {
            throw XiangqiEngineError.engineExited("引擎输入通道已关闭。")
        }
    }

    func readLine(timeout: TimeInterval) throws -> String? {
        guard let handle else { throw XiangqiEngineError.engineExited("引擎尚未启动。") }
        let milliseconds = Int32(max(0, min(timeout * 1000, Double(Int32.max))))
        guard let raw = pika_engine_read_line(handle, milliseconds) else { return nil }
        defer { pika_engine_free_string(raw) }
        return String(cString: raw)
    }

    func stop() {
        guard let handle else { return }
        self.handle = nil
        pika_engine_destroy(handle)
    }

    deinit {
        stop()
    }
}
