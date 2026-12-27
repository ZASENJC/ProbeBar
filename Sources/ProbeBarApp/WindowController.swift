import AppKit
import ProbeBarCore
import SwiftUI

/// Manages the native macOS Settings window and dynamically toggles Dock icon
/// visibility (`Regular` while Settings is open, `Accessory` once closed).
@MainActor
final class WindowController: NSObject, NSWindowDelegate {
    private let model: AppModel
    private var settingsWindow: NSWindow?

    init(model: AppModel) {
        self.model = model
        super.init()
    }

    func applyTheme(_ theme: ThemeMode) {
        let appearance: NSAppearance? = switch theme {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
        settingsWindow?.appearance = appearance
    }

    func openSettings() {
        NSApp.setActivationPolicy(.regular)

        if let existing = settingsWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hosting = NSHostingController(rootView: SettingsView(model: model))
        let window = NSWindow(contentViewController: hosting)
        window.title = "ProbeBar 设置"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titleVisibility = .visible
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unified
        window.isMovableByWindowBackground = true
        window.setContentSize(NSSize(width: 700, height: 540))
        window.minSize = NSSize(width: 600, height: 450)
        window.isReleasedWhenClosed = false
        window.center()
        window.delegate = self
        applyTheme(model.settings.theme)

        self.settingsWindow = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        guard let win = notification.object as? NSWindow, win === settingsWindow else { return }
        model.commitSettingsNow()
        // Hide Dock icon as soon as the Settings window closes.
        DispatchQueue.main.async {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
