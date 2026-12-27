import AppKit
import ProbeBarCore
import SwiftUI

struct PopoverView: View {
    @Bindable var model: AppModel
    let onClosePopover: () -> Void
    let onReadHeight: () -> CGFloat
    let onResizeHeight: (CGFloat) -> Void
    let onCommitHeight: (CGFloat) -> Void
    let onResetHeight: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            headerBar
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 8)

            if !model.snapshot.backendOK, let err = model.snapshot.error {
                errorBanner(err)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }

            if model.snapshot.backendOK || !model.snapshot.nodes.isEmpty {
                summarySection
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)

                filterBar
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }

            Divider()

            nodeListSection
                .frame(maxHeight: .infinity)

            Divider()

            footerBar
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 2)

            PopoverResizeHandle(
                onReadHeight: onReadHeight,
                onResizeHeight: onResizeHeight,
                onCommitHeight: onCommitHeight,
                onResetHeight: onResetHeight
            )
            .frame(height: 12)
            .help("上下拖动调整面板高度，双击恢复默认高度")
        }
        .frame(width: 376)
        .frame(maxHeight: .infinity)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(headerStatusColor)
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 1) {
                Text(model.snapshot.siteTitle.isEmpty ? "ProbeBar" : model.snapshot.siteTitle)
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(1)
                if model.snapshot.backendOK {
                    let agg = model.aggregate
                    Text("在线 \(agg.online) / \(agg.total)")
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            HStack(spacing: 2) {
                HeaderIconButton(
                    systemName: model.isPinned ? "pin.fill" : "pin",
                    help: model.isPinned ? "取消置顶" : "置顶面板（失焦不收起）",
                    active: model.isPinned
                ) {
                    model.isPinned.toggle()
                }
                HeaderIconButton(systemName: "arrow.clockwise", help: "立即刷新") {
                    model.reconnectNow()
                }
                HeaderIconButton(systemName: "safari", help: "在浏览器中打开面板") {
                    onClosePopover()
                    model.openWebDashboard()
                }
                HeaderIconButton(systemName: "gearshape", help: "设置…") {
                    onClosePopover()
                    model.onOpenSettings?()
                }
            }
        }
    }

    private var headerStatusColor: Color {
        switch model.trayIconState.severity {
        case .ok: .green
        case .warn: .orange
        case .err, .down: .red
        }
    }

    // MARK: - Error Banner

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.system(size: 12))
                .padding(.top, 1)
            Text(message)
                .font(.system(size: 11.5))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button("设置") {
                onClosePopover()
                model.onOpenSettings?()
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.orange.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.28), lineWidth: 0.75)
        )
    }

    // MARK: - Summary + Chart

    private var summarySection: some View {
        let agg = model.aggregate
        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                SummaryTile(
                    title: "上行",
                    value: ProbeFormat.rate(agg.netUp),
                    tint: .green
                )
                SummaryTile(
                    title: "下行",
                    value: ProbeFormat.rate(agg.netDown),
                    tint: .accentColor
                )
                SummaryTile(
                    title: "CPU",
                    value: String(format: "%.0f%%", agg.cpu),
                    tint: agg.cpu >= model.settings.cpuWarnPct ? .orange : .primary
                )
                SummaryTile(
                    title: "内存",
                    value: String(format: "%.0f%%", agg.memPct),
                    tint: agg.memPct >= model.settings.memWarnPct ? .orange : .primary
                )
            }

            VStack(spacing: 5) {
                HStack(spacing: 6) {
                    ChartMetricSwitcher(selection: model.settings.aggregateChartMetric) { metric in
                        model.setAggregateChartMetric(metric)
                    }

                    aggregateChartLegend(agg)

                    Spacer(minLength: 4)

                    HStack(spacing: 2) {
                        ForEach(ChartRange.allCases) { range in
                            Button(range.shortLabel) {
                                model.setChartRange(range)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: model.settings.chartRange == range ? .semibold : .regular).monospacedDigit())
                            .foregroundStyle(model.settings.chartRange == range ? .primary : .secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(model.settings.chartRange == range ? Color.primary.opacity(0.1) : .clear)
                            )
                        }
                    }
                }

                MetricChartView(
                    metric: model.settings.aggregateChartMetric,
                    ratePoints: model.aggregateChartSeries,
                    scalarPoints: model.aggregateScalarSeries,
                    maxRateY: model.sharedChartMaxRate,
                    cpuWarnPct: model.settings.cpuWarnPct,
                    height: 76
                )
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.75)
            )
        }
    }

    @ViewBuilder
    private func aggregateChartLegend(_ agg: FleetAggregate) -> some View {
        switch model.settings.aggregateChartMetric {
        case .rate:
            HStack(spacing: 7) {
                HStack(spacing: 3.5) {
                    Circle().fill(Color.green).frame(width: 5.5, height: 5.5)
                    Text("上行")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 3.5) {
                    Circle().fill(Color.accentColor).frame(width: 5.5, height: 5.5)
                    Text("下行")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
        case .latency:
            Text(agg.avgLatencyMs.map { "均值 \(Int($0.rounded())) ms" } ?? "无延迟数据")
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        case .loss:
            Text(agg.avgLossPct.map { String(format: "均值 %.1f%%", $0) } ?? "无丢包数据")
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        case .cpu:
            Text(String(format: "均值 %.1f%%", agg.cpu))
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    // MARK: - Search / Group / Tag / Sort Bar

    private var filterBar: some View {
        HStack(spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                TextField("搜索节点、地区或标签", text: $model.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !model.searchQuery.isEmpty {
                    Button {
                        model.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.055))
            )

            // Group menu
            if !model.availableGroups.isEmpty {
                Menu {
                    Button {
                        model.selectedGroup = nil
                    } label: {
                        Label("全部分组", systemImage: model.selectedGroup == nil ? "checkmark" : "")
                    }
                    Divider()
                    ForEach(model.availableGroups, id: \.self) { grp in
                        Button {
                            model.selectedGroup = grp
                        } label: {
                            Label(
                                ProbeFormat.groupDisplayName(grp),
                                systemImage: model.selectedGroup == grp ? "checkmark" : ""
                            )
                        }
                    }
                } label: {
                    FilterChipIcon(systemName: "folder", active: model.selectedGroup != nil)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("按分组筛选")
            }

            // Tag menu
            if !model.availableTags.isEmpty {
                Menu {
                    Button("清除标签筛选") {
                        model.selectedTags.removeAll()
                    }
                    .disabled(model.selectedTags.isEmpty)
                    Divider()
                    ForEach(model.availableTags, id: \.self) { tag in
                        Button {
                            if model.selectedTags.contains(tag) {
                                model.selectedTags.remove(tag)
                            } else {
                                model.selectedTags.insert(tag)
                            }
                        } label: {
                            Label(tag, systemImage: model.selectedTags.contains(tag) ? "checkmark" : "")
                        }
                    }
                } label: {
                    FilterChipIcon(systemName: "tag", active: !model.selectedTags.isEmpty)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("按标签筛选")
            }

            // Sort menu
            Menu {
                ForEach(NodeSortKey.allCases) { key in
                    Button {
                        model.setSort(key)
                    } label: {
                        if model.sortKey == key {
                            Label(
                                "\(key.label) (\(model.sortAscending ? "↑" : "↓"))",
                                systemImage: "checkmark"
                            )
                        } else {
                            Text(key.label)
                        }
                    }
                }
            } label: {
                FilterChipIcon(systemName: "arrow.up.arrow.down", active: model.sortKey != .defaultOrder)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("排序方式")
        }
    }

    // MARK: - Node List

    private var nodeListSection: some View {
        let nodes = model.visibleNodes
        return Group {
            if nodes.isEmpty {
                VStack(spacing: 8) {
                    Spacer(minLength: 24)
                    Image(systemName: model.settings.backendURL.isEmpty ? "server.rack" : "tray")
                        .font(.system(size: 24))
                        .foregroundStyle(.tertiary)
                    Text(emptyStateText)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    if model.hasActiveFilters {
                        Button("清除筛选条件") {
                            model.clearFilters()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else if model.settings.backendURL.isEmpty {
                        Button("前往配置探针") {
                            onClosePopover()
                            model.onOpenSettings?()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    Spacer(minLength: 24)
                }
                .frame(maxWidth: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(nodes) { node in
                            let nodeMetric = model.nodeChartMetric(for: node.uuid)
                            NodeRowView(
                                node: node,
                                badgeMode: model.effectiveBadge,
                                cpuWarn: model.settings.cpuWarnPct,
                                memWarn: model.settings.memWarnPct,
                                isExpanded: model.expandedNodeIDs.contains(node.uuid),
                                chartMetric: nodeMetric,
                                nodeRateSeries: model.nodeChartSeries(uuid: node.uuid),
                                nodeScalarSeries: model.nodeScalarSeries(uuid: node.uuid, metric: nodeMetric),
                                sharedChartMaxY: model.sharedChartMaxRate,
                                pingData: model.pingRecords[node.uuid],
                                onSelectChartMetric: { metric in
                                    model.setNodeChartMetric(for: node.uuid, metric: metric)
                                },
                                onToggle: {
                                    withAnimation(.easeInOut(duration: 0.18)) {
                                        model.toggleNodeExpanded(node.uuid)
                                    }
                                }
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .clipped()
            }
        }
    }

    private var emptyStateText: String {
        if model.settings.backendURL.isEmpty {
            return "尚未配置探针后端地址"
        }
        if model.hasActiveFilters {
            return "没有符合筛选条件的节点"
        }
        if !model.snapshot.nodes.isEmpty {
            return "所有节点已在设置中隐藏"
        }
        return "暂无节点数据"
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 6) {
            if let provider = model.snapshot.provider {
                Text("\(provider.label) · \(model.snapshot.transport.label)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            } else {
                Text(model.snapshot.transport.label)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if model.snapshot.lastUpdateMs > 0 && model.snapshot.backendOK {
                let updated = Date(timeIntervalSince1970: Double(model.snapshot.lastUpdateMs) / 1000.0)
                Text(updated, format: .dateTime.hour().minute().second())
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

private struct SummaryTile: View {
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }
}

private struct HeaderIconButton: View {
    let systemName: String
    let help: String
    var active = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(active ? Color.accentColor : Color.secondary)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(active ? Color.accentColor.opacity(0.14) : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct FilterChipIcon: View {
    let systemName: String
    let active: Bool

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(active ? Color.accentColor : Color.secondary)
            .frame(width: 26, height: 25)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(active ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.055))
            )
    }
}

/// Native AppKit bottom resize handle using screen-space mouse coordinates so
/// resizing `NSPopover` never jitters from view-local coordinate feedback.
private struct PopoverResizeHandle: NSViewRepresentable {
    let onReadHeight: () -> CGFloat
    let onResizeHeight: (CGFloat) -> Void
    let onCommitHeight: (CGFloat) -> Void
    let onResetHeight: () -> Void

    func makeNSView(context: Context) -> ResizeGripNSView {
        let view = ResizeGripNSView()
        view.onReadHeight = onReadHeight
        view.onResizeHeight = onResizeHeight
        view.onCommitHeight = onCommitHeight
        view.onResetHeight = onResetHeight
        return view
    }

    func updateNSView(_ nsView: ResizeGripNSView, context: Context) {
        nsView.onReadHeight = onReadHeight
        nsView.onResizeHeight = onResizeHeight
        nsView.onCommitHeight = onCommitHeight
        nsView.onResetHeight = onResetHeight
    }
}

private final class ResizeGripNSView: NSView {
    var onReadHeight: (() -> CGFloat)?
    var onResizeHeight: ((CGFloat) -> Void)?
    var onCommitHeight: ((CGFloat) -> Void)?
    var onResetHeight: (() -> Void)?

    private var isHovering = false
    private var isDragging = false
    private var dragStartMouseY: CGFloat = 0
    private var dragStartHeight: CGFloat = 540
    private var trackingArea: NSTrackingArea?

    override var mouseDownCanMoveWindow: Bool { false }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .resizeUpDown)
    }

    override func mouseEntered(with event: NSEvent) {
        isHovering = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onResetHeight?()
            return
        }
        isDragging = true
        dragStartMouseY = NSEvent.mouseLocation.y
        dragStartHeight = onReadHeight?() ?? CGFloat(PopoverHeightBounds.defaultHeight)
        NSCursor.resizeUpDown.push()
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        // Popover hangs below the menu bar: dragging downwards lowers screen Y
        // and increases popover height.
        let delta = dragStartMouseY - NSEvent.mouseLocation.y
        onResizeHeight?(dragStartHeight + delta)
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragging else { return }
        let delta = dragStartMouseY - NSEvent.mouseLocation.y
        isDragging = false
        NSCursor.pop()
        needsDisplay = true
        onCommitHeight?(dragStartHeight + delta)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let pillWidth: CGFloat = isDragging ? 44 : (isHovering ? 40 : 32)
        let pillHeight: CGFloat = 3.5
        let rect = NSRect(
            x: (bounds.width - pillWidth) / 2,
            y: (bounds.height - pillHeight) / 2,
            width: pillWidth,
            height: pillHeight
        )
        let alpha: CGFloat = isDragging ? 0.55 : (isHovering ? 0.38 : 0.20)
        NSColor.labelColor.withAlphaComponent(alpha).setFill()
        NSBezierPath(roundedRect: rect, xRadius: pillHeight / 2, yRadius: pillHeight / 2).fill()
    }
}
