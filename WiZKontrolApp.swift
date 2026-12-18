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
                .help("WiZ Kontrol")
        }
        .menuBarExtraStyle(.window)

        Window("WiZ Kontrol", id: "details") {
            DetailedControlsView(store: store, updaterController: updaterController)
        }
        .defaultSize(width: 760, height: 680)
    }
}
