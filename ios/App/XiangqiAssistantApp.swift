import SwiftUI

@main
struct XiangqiAssistantApp: App {
    init() {
        // The network is intentionally not redistributed by this repository.
        // Add a properly licensed offline NNUE file to the app bundle to enable analysis.
        let networkURL = Bundle.main.url(
            forResource: "pikafish",
            withExtension: "nnue"
        ) ?? Bundle.main.url(
            forResource: "pikafish",
            withExtension: "nnue",
            subdirectory: "Resources"
        )
        if let networkURL {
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
