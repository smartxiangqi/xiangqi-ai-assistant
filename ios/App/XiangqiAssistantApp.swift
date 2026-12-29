import SwiftUI

@main
struct XiangqiAssistantApp: App {
    init() {
        // The network is intentionally not redistributed by this repository.
        // Add a properly licensed offline NNUE file to the app bundle to enable analysis.
        if let networkURL = Bundle.main.url(
            forResource: "PikafishNetwork",
            withExtension: "nnue"
        ) {
            EngineManager.shared.configure(
                transport: PikafishNativeTransport(networkURL: networkURL)
            )
        }
    }

    var body: some Scene {
        WindowGroup {
            XiangqiMonitorView()
        }
    }
}
