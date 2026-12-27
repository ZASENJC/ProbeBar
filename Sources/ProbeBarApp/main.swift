import AppKit
import ProbeBarCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private var statusBar: StatusBarController?
    private var windows: WindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Stay hidden from the Dock by default; only show Dock icon while
        // the Settings window is open.
        NSApp.setActivationPolicy(.accessory)
        installMainMenu()

        let windows = WindowController(model: model)
        let statusBar = StatusBarController(model: model)
        self.windows = windows
        self.statusBar = statusBar

        model.onStatusBarNeedsUpdate = { [weak statusBar] in
            statusBar?.applyTrayState()
        }
        model.onPinChanged = { [weak statusBar] _ in
            statusBar?.syncPopoverBehavior()
        }
        model.onThemeChanged = { [weak statusBar, weak windows] theme in
            statusBar?.applyTheme(theme)
            windows?.applyTheme(theme)
        }
        model.onOpenSettings = { [weak windows] in
            windows?.openSettings()
        }
        model.onResetPopoverHeight = { [weak statusBar] in
            statusBar?.applySavedPopoverHeight()
        }

        model.start()

        if model.settings.backendURL.isEmpty {
            windows.openSettings()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            windows?.openSettings()
        }
        return true
    }

    /// Standard App + Edit + Window menu so Cmd+C / Cmd+V / Cmd+A / Cmd+W / Cmd+Q
    /// work natively inside SwiftUI TextFields and Settings windows.
    private func installMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "退出 ProbeBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
