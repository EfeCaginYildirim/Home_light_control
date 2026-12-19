import AppKit
import SwiftUI
import Sparkle

@MainActor
final class HomeLightControlAppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    let store = LightStore()
    let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var detailWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menuBarImage = NSImage(systemSymbolName: "lightbulb.max.fill", accessibilityDescription: "Home Light Control")
        menuBarImage?.isTemplate = true
        item.button?.image = menuBarImage
        item.button?.imagePosition = .imageOnly
        item.button?.toolTip = "Home Light Control"
        item.button?.setAccessibilityLabel("Home Light Control")
        item.button?.target = self
        item.button?.action = #selector(togglePopover(_:))
        statusItem = item

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        let menuController = NSHostingController(
            rootView: MenuContentView(
                store: store,
                updaterController: updaterController,
                openDetails: { [weak self] in self?.openDetailsWindow() }
            )
        )
        menuController.sizingOptions = [.preferredContentSize]
        popover.contentViewController = menuController
        popover.contentSize = menuController.sizeThatFits(in: NSSize(width: 350, height: 620))
        self.popover = popover
    }

    @objc private func togglePopover(_ sender: Any?) {
        if let detailWindow, detailWindow.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            detailWindow.makeKeyAndOrderFront(sender)
            return
        }

        guard let popover else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            showPopover()
        }
    }

    private func openDetailsWindow() {
        popover?.close()

        if let detailWindow {
            NSApp.activate(ignoringOtherApps: true)
            detailWindow.makeKeyAndOrderFront(nil)
            return
        }

        let content = DetailedControlsView(store: store, updaterController: updaterController)
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.title = "Home Light Control"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 800, height: 700))
        window.minSize = NSSize(width: 760, height: 650)
        window.isReleasedWhenClosed = false
        window.delegate = self
        detailWindow = window

        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func showPopover() {
        guard let popover, let button = statusItem?.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    func windowWillClose(_ notification: Notification) {
        guard let detailWindow else { return }
        guard let closingWindow = notification.object as? NSWindow,
              closingWindow === detailWindow else { return }
        self.detailWindow = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self, self.detailWindow == nil else { return }
            self.showPopover()
        }
    }
}
