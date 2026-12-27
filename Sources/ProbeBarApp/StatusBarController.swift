import AppKit
import ProbeBarCore
import SwiftUI

/// Controls the native macOS menu bar item (`NSStatusItem`), Retina template
/// icon, two-line monospaced rate title, left-click `NSPopover`, and right-click
/// native `NSMenu`.
@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private static let popoverWidth: CGFloat = 376

    private let model: AppModel
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let contextMenu: NSMenu
    private let autostartMenuItem: NSMenuItem

    private var lastTrayRender = Date.distantPast
    private var globalClickMonitor: Any?
    private var currentPopoverHeight: CGFloat

    init(model: AppModel) {
        self.model = model
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        self.contextMenu = NSMenu()
        self.autostartMenuItem = NSMenuItem(
            title: "开机自启",
            action: #selector(toggleAutostart),
            keyEquivalent: ""
        )
        self.currentPopoverHeight = CGFloat(PopoverHeightBounds.clamp(model.settings.popoverHeight))
        super.init()

        configureStatusButton()
        configurePopover()
        configureContextMenu()
        applyTrayState(force: true)
    }

    private func configureStatusButton() {
        guard let button = statusItem.button else { return }
        button.imagePosition = .imageLeading
        button.target = self
        button.action = #selector(handleStatusClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.toolTip = "ProbeBar · 正在连接后端…"
    }

    private func configurePopover() {
        let initialHeight = clampedPopoverHeight(Double(currentPopoverHeight))
        currentPopoverHeight = initialHeight
        popover.contentSize = NSSize(width: Self.popoverWidth, height: initialHeight)
        popover.behavior = model.settings.keepPopoverOpen ? .applicationDefined : .transient
        popover.animates = true
        popover.delegate = self

        let rootView = PopoverView(
            model: model,
            onClosePopover: { [weak self] in
                self?.closePopover()
            },
            onReadHeight: { [weak self] in
                self?.currentPopoverHeight ?? CGFloat(PopoverHeightBounds.defaultHeight)
            },
            onResizeHeight: { [weak self] proposed in
                self?.applyInteractivePopoverHeight(proposed)
            },
            onCommitHeight: { [weak self] proposed in
                self?.commitPopoverHeight(proposed)
            },
            onResetHeight: { [weak self] in
                self?.resetPopoverHeight()
            }
        )
        let hosting = NSHostingController(rootView: rootView)
        hosting.sizingOptions = []
        hosting.view.wantsLayer = true
        popover.contentViewController = hosting
    }

    private func availablePopoverScreenHeight() -> Double? {
        let screen = statusItem.button?.window?.screen ?? NSScreen.main
        guard let screen else { return nil }
        let visible = screen.visibleFrame
        if let button = statusItem.button, let win = button.window {
            let rectInWin = button.convert(button.bounds, to: nil)
            let rectOnScreen = win.convertToScreen(rectInWin)
            let belowBar = Double(rectOnScreen.minY - visible.minY)
            if belowBar > 0 {
                return min(belowBar, Double(visible.height))
            }
        }
        return Double(visible.height)
    }

    private func clampedPopoverHeight(_ proposed: Double) -> CGFloat {
        CGFloat(PopoverHeightBounds.clamp(proposed, availableScreenHeight: availablePopoverScreenHeight()).rounded())
    }

    private func applyInteractivePopoverHeight(_ proposed: CGFloat) {
        let target = clampedPopoverHeight(Double(proposed))
        guard abs(target - currentPopoverHeight) >= 0.5 else { return }
        currentPopoverHeight = target
        let prevAnim = popover.animates
        popover.animates = false
        popover.contentSize = NSSize(width: Self.popoverWidth, height: target)
        popover.animates = prevAnim
    }

    private func commitPopoverHeight(_ proposed: CGFloat) {
        let target = clampedPopoverHeight(Double(proposed))
        currentPopoverHeight = target
        let prevAnim = popover.animates
        popover.animates = false
        popover.contentSize = NSSize(width: Self.popoverWidth, height: target)
        popover.animates = prevAnim
        model.savePopoverHeight(Double(target))
    }

    private func resetPopoverHeight() {
        let target = clampedPopoverHeight(PopoverHeightBounds.defaultHeight)
        currentPopoverHeight = target
        popover.contentSize = NSSize(width: Self.popoverWidth, height: target)
        model.savePopoverHeight(Double(target))
    }

    private func configureContextMenu() {
        let refreshItem = NSMenuItem(title: "立即刷新", action: #selector(refreshNow), keyEquivalent: "r")
        refreshItem.target = self

        let openWebItem = NSMenuItem(title: "在浏览器打开面板", action: #selector(openWeb), keyEquivalent: "")
        openWebItem.target = self

        let settingsItem = NSMenuItem(title: "设置…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self

        autostartMenuItem.target = self
        autostartMenuItem.state = model.launchAtLogin ? .on : .off

        let quitItem = NSMenuItem(title: "退出 ProbeBar", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self

        contextMenu.addItem(refreshItem)
        contextMenu.addItem(openWebItem)
        contextMenu.addItem(.separator())
        contextMenu.addItem(settingsItem)
        contextMenu.addItem(autostartMenuItem)
        contextMenu.addItem(.separator())
        contextMenu.addItem(quitItem)
    }

    func applyTheme(_ theme: ThemeMode) {
        let appearance: NSAppearance? = switch theme {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
        popover.appearance = appearance
    }

    func syncPopoverBehavior() {
        let stayOpen = model.isPinned || model.settings.keepPopoverOpen
        popover.behavior = stayOpen ? .applicationDefined : .transient
    }

    func applyTrayState(force: Bool = false) {
        if !force && Date().timeIntervalSince(lastTrayRender) < 0.9 {
            return
        }
        lastTrayRender = Date()

        guard let button = statusItem.button else { return }
        let iconState = model.trayIconState
        let agg = model.aggregate

        button.image = Self.renderStatusIcon(state: iconState)

        if model.settings.showMenuBarText && model.snapshot.backendOK {
            button.attributedTitle = Self.buildTwoLineRateTitle(up: agg.netUp, down: agg.netDown)
        } else {
            button.attributedTitle = NSAttributedString(string: "")
            button.title = ""
        }

        if !model.snapshot.backendOK {
            let err = model.snapshot.error ?? "后端不可达"
            button.toolTip = "ProbeBar · 后端不可达\n\(err)"
        } else {
            button.toolTip = String(
                format: "ProbeBar · 在线 %d/%d\nCPU %.0f%% · 内存 %.0f%%\n↑%@  ↓%@",
                agg.online,
                agg.total,
                agg.cpu,
                agg.memPct,
                ProbeFormat.rate(agg.netUp),
                ProbeFormat.rate(agg.netDown)
            )
        }

        autostartMenuItem.state = model.launchAtLogin ? .on : .off
    }

    // MARK: - Click Handling

    @objc private func handleStatusClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            togglePopover()
            return
        }
        let isRightClick = event.type == .rightMouseUp
            || (event.type == .leftMouseUp && event.modifierFlags.contains(.control))
        if isRightClick {
            closePopover()
            autostartMenuItem.state = model.launchAtLogin ? .on : .off
            statusItem.menu = contextMenu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            togglePopover()
        }
    }

    func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    func showPopover() {
        guard let button = statusItem.button else { return }
        syncPopoverBehavior()
        // Re-clamp remembered height against the active screen so moving from
        // an external monitor back to a laptop display never overflows the Dock.
        let target = clampedPopoverHeight(model.settings.popoverHeight)
        currentPopoverHeight = target
        popover.contentSize = NSSize(width: Self.popoverWidth, height: target)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        installGlobalClickMonitor()
    }

    func closePopover() {
        removeGlobalClickMonitor()
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        removeGlobalClickMonitor()
    }

    private func installGlobalClickMonitor() {
        removeGlobalClickMonitor()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.popover.isShown else { return }
                if !self.model.isPinned && !self.model.settings.keepPopoverOpen {
                    self.closePopover()
                }
            }
        }
    }

    private func removeGlobalClickMonitor() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
    }

    // MARK: - Menu Actions

    @objc private func refreshNow() {
        model.reconnectNow()
    }

    @objc private func openWeb() {
        model.openWebDashboard()
    }

    @objc private func openSettings() {
        closePopover()
        model.onOpenSettings?()
    }

    @objc private func toggleAutostart() {
        model.setLaunchAtLogin(!model.launchAtLogin)
        autostartMenuItem.state = model.launchAtLogin ? .on : .off
    }

    @objc private func quitApp() {
        model.stop()
        NSApp.terminate(nil)
    }

    // MARK: - Native Vector Template Icon & Two-Line Rate Text

    private static func renderStatusIcon(state: TrayIconState) -> NSImage {
        let size = NSSize(width: 16, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.labelColor.set()
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let radius: CGFloat = 5.0

            // Outer ring (~11.35pt optical diameter, matching native macOS menu bar icons)
            let ring = NSBezierPath(
                ovalIn: NSRect(
                    x: center.x - radius,
                    y: center.y - radius,
                    width: radius * 2,
                    height: radius * 2
                )
            )
            ring.lineWidth = 1.35

            if state.severity == .down || (state.severity == .err && !state.hasOfflineBadge) {
                ring.stroke()
                // Diagonal slash for offline / unreachable
                let slash = NSBezierPath()
                slash.move(to: NSPoint(x: 3.4, y: 3.4))
                slash.line(to: NSPoint(x: 12.6, y: 12.6))
                slash.lineWidth = 1.4
                slash.lineCapStyle = .round
                slash.stroke()
            } else {
                ring.stroke()
                // Inner pulse dot
                let dotR: CGFloat = 1.65
                let core = NSBezierPath(
                    ovalIn: NSRect(
                        x: center.x - dotR,
                        y: center.y - dotR,
                        width: dotR * 2,
                        height: dotR * 2
                    )
                )
                core.fill()

                // Warning / partial-offline corner indicator
                if state.severity == .warn || state.severity == .err || state.hasOfflineBadge {
                    let badgeR: CGFloat = 1.75
                    let badge = NSBezierPath(
                        ovalIn: NSRect(
                            x: rect.maxX - badgeR * 2 - 0.8,
                            y: rect.maxY - badgeR * 2 - 0.8,
                            width: badgeR * 2,
                            height: badgeR * 2
                        )
                    )
                    badge.fill()
                }
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func buildTwoLineRateTitle(up: Double, down: Double) -> NSAttributedString {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 8.0, weight: .medium)
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = 8.2
        style.maximumLineHeight = 8.2
        style.lineSpacing = 0.0
        style.tabStops = [NSTextTab(textAlignment: .right, location: 48.0, options: [:])]

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .paragraphStyle: style,
            .baselineOffset: -3.25,
        ]
        let text = "↑\t\(ProbeFormat.menuBarRate(up))\n↓\t\(ProbeFormat.menuBarRate(down))"
        return NSAttributedString(string: text, attributes: attrs)
    }
}
