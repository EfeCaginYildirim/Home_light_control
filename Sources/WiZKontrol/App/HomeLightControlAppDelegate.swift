import AppKit
import SwiftUI
import Sparkle
import WiZKontrolCore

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
    private var outsideClickMonitor: Any?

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
                checkForUpdates: { [weak self] in self?.updaterController.checkForUpdates(nil) },
                openDetails: { [weak self] in self?.openDetailsWindow() }
            )
        )
        menuController.sizingOptions = [.preferredContentSize]
        popover.contentViewController = menuController
        popover.contentSize = menuController.sizeThatFits(in: NSSize(width: 350, height: 620))
        self.popover = popover
    }

    /// Opening the app again (Finder, Launchpad, `open`) shows the menu bar
    /// popover; returning false stops SwiftUI from opening a window itself.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let detailWindow, detailWindow.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            detailWindow.makeKeyAndOrderFront(nil)
        } else if popover?.isShown != true {
            // The user opened the app explicitly, so taking focus is expected;
            // an inactive app cannot present the popover.
            NSApp.activate(ignoringOtherApps: true)
            DispatchQueue.main.async { [weak self] in self?.showPopover() }
        }
        return false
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

        let content = DetailedControlsView(
            store: store,
            checkForUpdates: { [weak self] in self?.updaterController.checkForUpdates(nil) }
        )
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
        store.refreshIfIdle()
        // A menu bar click doesn't activate the app, so the popover would open
        // unfocused: controls look inactive (the prominent button stays gray)
        // until the user clicks inside it once. Take focus right away instead.
        activateApp()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        monitorForOutsideClicks()
    }

    /// `activate(ignoringOtherApps:)` is deprecated from macOS 14, where apps
    /// activate cooperatively; a click on our own status item allows it.
    private func activateApp() {
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func monitorForOutsideClicks() {
        guard outsideClickMonitor == nil else { return }
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.closePopoverIfClickedOutside(at: NSEvent.mouseLocation)
            }
        }
    }

    private func closePopoverIfClickedOutside(at location: NSPoint) {
        guard let popover, popover.isShown else {
            removeOutsideClickMonitor()
            return
        }

        let popoverFrame = popover.contentViewController?.view.window?.frame ?? .zero
        let statusItemFrame: NSRect = {
            guard let button = statusItem?.button, let window = button.window else { return .zero }
            return window.convertToScreen(button.convert(button.bounds, to: nil))
        }()

        guard !popoverFrame.contains(location), !statusItemFrame.contains(location) else { return }
        popover.performClose(nil)
    }

    private func removeOutsideClickMonitor() {
        guard let outsideClickMonitor else { return }
        NSEvent.removeMonitor(outsideClickMonitor)
        self.outsideClickMonitor = nil
    }

    func popoverDidClose(_ notification: Notification) {
        removeOutsideClickMonitor()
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
