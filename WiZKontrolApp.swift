import SwiftUI
import Sparkle

@main
struct WiZKontrolApp: App {
    @StateObject private var store = LightStore()
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(store: store, updaterController: updaterController)
        } label: {
            Image(systemName: "lightbulb.max.fill")
                .symbolRenderingMode(.hierarchical)
                .help("Home Light Control")
        }
        .menuBarExtraStyle(.window)

        Window("Home Light Control", id: "details") {
            DetailedControlsView(store: store, updaterController: updaterController)
        }
        .defaultSize(width: 800, height: 700)
    }
}
