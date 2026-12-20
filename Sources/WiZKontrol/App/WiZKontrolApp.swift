import SwiftUI
import AppKit

@main
struct WiZKontrolApp: App {
    @NSApplicationDelegateAdaptor(HomeLightControlAppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
