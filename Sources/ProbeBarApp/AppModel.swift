import AppKit
import Foundation
import Observation
import ProbeBarCore
import ServiceManagement

public enum NodeSortKey: String, CaseIterable, Identifiable, Sendable {
    case defaultOrder
    case name
    case cpu
    case mem
    case net
    case traffic
    case latency
    case loss
    case expiry

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .defaultOrder: "默认排序"
        case .name: "名称"
        case .cpu: "CPU"
        case .mem: "内存"
        case .net: "实时网速"
        case .traffic: "累计流量"
        case .latency: "延迟"
        case .loss: "丢包"
        case .expiry: "到期时间"
        }
    }
}

@MainActor
@Observable
final class AppModel {
    private let store: SettingsStore
    private var engine: MonitorEngine?
    private var saveTask: Task<Void, Never>?

    var settings: AppSettings
    var snapshot: MonitorSnapshot = .offline("正在连接后端…")
    var history = NetHistoryBuffer()
    var pingRecords: [String: PingData] = [:]
    var rangeHistory: [HistoryCacheKey: PingData] = [:]
    var isPinned = false {
        didSet { onPinChanged?(isPinned) }
    }
    var searchQuery = ""
    var selectedGroup: String?
    var selectedTags: Set<String> = []
    var sortKey: NodeSortKey = .defaultOrder
    var sortAscending = true
    var expandedNodeIDs: Set<String> = []

    // Settings UI transient state
    var testStatus: TestState = .idle
    var nodePickerOptions: [NodeOption] = []
    var nodePickerStatus: String = ""
    var isLoadingNodes = false
    var launchAtLogin: Bool = false

    enum TestState: Equatable {
        case idle
        case testing
        case success(String)
        case failure(String)
    }

    var onStatusBarNeedsUpdate: (() -> Void)?
    var onPinChanged: ((Bool) -> Void)?
    var onThemeChanged: ((ThemeMode) -> Void)?
    var onOpenSettings: (() -> Void)?
    var onResetPopoverHeight: (() -> Void)?

    init(store: SettingsStore = SettingsStore()) {
        self.store = store
        self.settings = store.load()
        self.launchAtLogin = Self.readLaunchAtLogin()
    }

    func start() {
        let engine = MonitorEngine(settings: settings) { [weak self] update in
            await MainActor.run {
                self?.applyEngineUpdate(update)
            }
        }
        self.engine = engine
        Task { await engine.start() }
        onThemeChanged?(settings.theme)
        onStatusBarNeedsUpdate?()
    }

    func stop() {
        let eng = engine
        Task { await eng?.stop() }
    }

    private func applyEngineUpdate(_ update: EngineUpdate) {
        snapshot = update.snapshot
        history = update.history
        pingRecords = update.pingRecords
        rangeHistory = update.rangeHistory
        if nodePickerOptions.isEmpty && !snapshot.nodes.isEmpty {
            nodePickerOptions = snapshot.nodes.map { NodeOption(uuid: $0.uuid, name: $0.name, tags: $0.tags) }
        }
        if let activeGroup = selectedGroup, !availableGroups.contains(activeGroup) {
            selectedGroup = nil
        }
        let validTags = Set(availableTags)
        selectedTags.formIntersection(validTags)
        onStatusBarNeedsUpdate?()
    }

    // MARK: - Settings Persistence

    func scheduleSaveSettings() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            self?.commitSettingsNow()
        }
    }

    func commitSettingsNow() {
        saveTask?.cancel()
        let clean = settings.sanitized()
        if clean != settings {
            settings = clean
        }
        try? store.save(clean)
        onThemeChanged?(clean.theme)
        onStatusBarNeedsUpdate?()
        let eng = engine
        Task { await eng?.updateSettings(clean) }
    }

    func reconnectNow() {
        let eng = engine
        Task { await eng?.reconnectNow() }
    }

    func toggleNodeExpanded(_ uuid: String) {
        if expandedNodeIDs.contains(uuid) {
            expandedNodeIDs.remove(uuid)
        } else {
            expandedNodeIDs.insert(uuid)
            let range = nodeChartRange(for: uuid)
            let eng = engine
            Task { await eng?.requestNodeHistory(uuid: uuid, range: range) }
        }
    }

    func toggleNodeHidden(_ uuid: String, visible: Bool) {
        var set = Set(settings.hiddenNodes)
        if visible {
            set.remove(uuid)
        } else {
            set.insert(uuid)
        }
        settings.hiddenNodes = Array(set).sorted()
        commitSettingsNow()
    }

    func showAllNodes() {
        settings.hiddenNodes = []
        commitSettingsNow()
    }

    func hideAllListedNodes() {
        settings.hiddenNodes = nodePickerOptions.map(\.uuid)
        commitSettingsNow()
    }

    func setChartRange(_ range: ChartRange) {
        settings.chartRange = range
        commitSettingsNow()
        let eng = engine
        Task { await eng?.requestFleetHistory(range: range) }
    }

    func savePopoverHeight(_ height: Double) {
        let clamped = PopoverHeightBounds.clamp(height).rounded()
        guard settings.popoverHeight != clamped else { return }
        settings.popoverHeight = clamped
        try? store.save(settings.sanitized())
    }

    func resetPopoverHeight() {
        savePopoverHeight(PopoverHeightBounds.defaultHeight)
        onResetPopoverHeight?()
    }

    func setAggregateChartMetric(_ metric: ChartMetric) {
        guard settings.aggregateChartMetric != metric else { return }
        settings.aggregateChartMetric = metric
        try? store.save(settings.sanitized())
    }

    func nodeChartMetric(for uuid: String) -> ChartMetric {
        settings.nodeChartMetrics[uuid] ?? .rate
    }

    func setNodeChartMetric(for uuid: String, metric: ChartMetric) {
        if metric == .rate {
            settings.nodeChartMetrics.removeValue(forKey: uuid)
        } else {
            settings.nodeChartMetrics[uuid] = metric
        }
        try? store.save(settings.sanitized())
    }

    func nodeChartRange(for uuid: String) -> ChartRange {
        settings.nodeChartRanges[uuid] ?? settings.chartRange
    }

    func setNodeChartRange(for uuid: String, range: ChartRange) {
        settings.nodeChartRanges[uuid] = range
        try? store.save(settings.sanitized())
        let eng = engine
        Task { await eng?.requestNodeHistory(uuid: uuid, range: range) }
    }

    func setSort(_ key: NodeSortKey) {
        if sortKey == key {
            sortAscending.toggle()
        } else {
            sortKey = key
            // Metric sorts naturally put highest usage first; name/default put ascending first.
            switch key {
            case .defaultOrder, .name, .latency, .expiry:
                sortAscending = true
            case .cpu, .mem, .net, .traffic, .loss:
                sortAscending = false
            }
        }
    }

    func clearFilters() {
        searchQuery = ""
        selectedGroup = nil
        selectedTags.removeAll()
    }

    // MARK: - Connection Test & Node Picker

    func runConnectionTest() {
        let current = settings.sanitized()
        testStatus = .testing
        Task {
            do {
                let result = try await ProviderRouter.testConnection(settings: current)
                await MainActor.run {
                    self.testStatus = .success(result.summaryMessage)
                    self.nodePickerOptions = result.nodes
                    self.nodePickerStatus = "共 \(result.nodes.count) 个节点"
                }
            } catch {
                await MainActor.run {
                    self.testStatus = .failure(error.localizedDescription)
                }
            }
        }
    }

    func refreshNodeOptions() {
        let current = settings.sanitized()
        isLoadingNodes = true
        nodePickerStatus = "正在获取…"
        Task {
            do {
                let result = try await ProviderRouter.testConnection(settings: current)
                await MainActor.run {
                    self.nodePickerOptions = result.nodes
                    self.nodePickerStatus = "共 \(result.nodes.count) 个节点"
                    self.isLoadingNodes = false
                }
                await engine?.reconnectNow()
            } catch {
                await MainActor.run {
                    self.nodePickerStatus = error.localizedDescription
                    self.isLoadingNodes = false
                }
            }
        }
    }

    // MARK: - System Integration

    func openWebDashboard() {
        guard let base = try? ProbeFormat.normalizeBaseURL(settings.backendURL),
              let url = URL(string: base)
        else {
            onOpenSettings?()
            return
        }
        NSWorkspace.shared.open(url)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = Self.readLaunchAtLogin()
        } catch {
            launchAtLogin = Self.readLaunchAtLogin()
        }
    }

    private static func readLaunchAtLogin() -> Bool {
        SMAppService.mainApp.status == .enabled
    }

    // MARK: - Computed View Data

    var aggregate: FleetAggregate {
        FleetAggregate.compute(from: snapshot.nodes)
    }

    var trayIconState: TrayIconState {
        TrayIconState.evaluate(settings: settings, snapshot: snapshot)
    }

    var unhiddenNodes: [NodeSnapshot] {
        let hidden = Set(settings.hiddenNodes)
        return snapshot.nodes.filter { !hidden.contains($0.uuid) }
    }

    var availableGroups: [String] {
        let groups = Set(unhiddenNodes.map(\.group).filter { !$0.isEmpty })
        var list = groups.sorted {
            ProbeFormat.groupDisplayName($0).localizedStandardCompare(ProbeFormat.groupDisplayName($1)) == .orderedAscending
        }
        let hasUngrouped = unhiddenNodes.contains { $0.group.isEmpty }
        if hasUngrouped && !list.isEmpty {
            list.append("")
        }
        return list
    }

    var availableTags: [String] {
        let tags = Set(unhiddenNodes.flatMap(\.tags))
        return tags.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var effectiveBadge: NodeBadge {
        if settings.nodeBadge == .tags && !unhiddenNodes.isEmpty && availableTags.isEmpty {
            return .net
        }
        return settings.nodeBadge
    }

    var hasActiveFilters: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || selectedGroup != nil
            || !selectedTags.isEmpty
    }

    var visibleNodes: [NodeSnapshot] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = unhiddenNodes.filter { node in
            if let grp = selectedGroup, node.group != grp {
                return false
            }
            if !selectedTags.isEmpty && !node.tags.contains(where: { selectedTags.contains($0) }) {
                return false
            }
            if !q.isEmpty {
                let hit = node.name.lowercased().contains(q)
                    || node.region.lowercased().contains(q)
                    || node.group.lowercased().contains(q)
                    || ProbeFormat.groupDisplayName(node.group).lowercased().contains(q)
                    || node.tags.contains(where: { $0.lowercased().contains(q) })
                if !hit { return false }
            }
            return true
        }

        return filtered.sorted { a, b in
            compareNodes(a, b)
        }
    }

    private func compareNodes(_ a: NodeSnapshot, _ b: NodeSnapshot) -> Bool {
        switch sortKey {
        case .defaultOrder:
            if a.sortOrder != b.sortOrder {
                return sortAscending ? a.sortOrder < b.sortOrder : a.sortOrder > b.sortOrder
            }
            return compareName(a, b, asc: sortAscending)
        case .name:
            return compareName(a, b, asc: sortAscending)
        case .cpu:
            return compareOptional(a.online && a.hasMetrics ? a.cpuUsage : nil,
                                   b.online && b.hasMetrics ? b.cpuUsage : nil, a, b)
        case .mem:
            return compareOptional(a.online && a.hasMetrics ? a.memPct : nil,
                                   b.online && b.hasMetrics ? b.memPct : nil, a, b)
        case .net:
            return compareOptional(a.online && a.hasMetrics ? (a.netUp + a.netDown) : nil,
                                   b.online && b.hasMetrics ? (b.netUp + b.netDown) : nil, a, b)
        case .traffic:
            return compareOptional(Double(a.totalUp &+ a.totalDown),
                                   Double(b.totalUp &+ b.totalDown), a, b)
        case .latency:
            return compareOptional(a.latencyMs, b.latencyMs, a, b)
        case .loss:
            return compareOptional(a.lossShare, b.lossShare, a, b)
        case .expiry:
            let da = ProbeFormat.remainingDays(expiredAt: a.expiredAt).map(Double.init)
            let db = ProbeFormat.remainingDays(expiredAt: b.expiredAt).map(Double.init)
            return compareOptional(da, db, a, b)
        }
    }

    private func compareName(_ a: NodeSnapshot, _ b: NodeSnapshot, asc: Bool) -> Bool {
        let ord = a.name.localizedStandardCompare(b.name)
        return asc ? ord == .orderedAscending : ord == .orderedDescending
    }

    private func compareOptional(_ va: Double?, _ vb: Double?, _ a: NodeSnapshot, _ b: NodeSnapshot) -> Bool {
        switch (va, vb) {
        case (nil, nil):
            return compareName(a, b, asc: true)
        case (nil, .some):
            return false
        case (.some, nil):
            return true
        case (let x?, let y?):
            if x == y { return compareName(a, b, asc: true) }
            return sortAscending ? x < y : x > y
        }
    }

    private func historyMap(for range: ChartRange) -> [String: PingData] {
        var out: [String: PingData] = [:]
        for node in snapshot.nodes {
            if let exact = rangeHistory[HistoryCacheKey(uuid: node.uuid, range: range)] {
                out[node.uuid] = exact
            } else if range.rawValue <= ChartRange.oneHour.rawValue, let oneH = pingRecords[node.uuid] {
                out[node.uuid] = oneH
            }
        }
        return out
    }

    private func nodeHistory(uuid: String, range: ChartRange) -> PingData? {
        if let exact = rangeHistory[HistoryCacheKey(uuid: uuid, range: range)] {
            return exact
        }
        if range.rawValue <= ChartRange.oneHour.rawValue {
            return pingRecords[uuid]
        }
        return nil
    }

    var aggregateChartSeries: [NetPoint] {
        let range = settings.chartRange
        return history.aggregateSeries(
            rangeSecs: range.rawValue,
            backendHistory: historyMap(for: range)
        )
    }

    func nodeChartSeries(uuid: String, range: ChartRange) -> [NetPoint] {
        history.nodeSeries(
            uuid: uuid,
            rangeSecs: range.rawValue,
            backendHistory: nodeHistory(uuid: uuid, range: range)
        )
    }

    var aggregateScalarSeries: [ScalarPoint] {
        let range = settings.chartRange
        let map = historyMap(for: range)
        switch settings.aggregateChartMetric {
        case .rate:
            return []
        case .cpu:
            return history.aggregateCPUSeries(rangeSecs: range.rawValue, backendHistory: map)
        case .latency:
            return history.aggregateLatencySeries(rangeSecs: range.rawValue, pingRecords: map)
        case .loss:
            return history.aggregateLossSeries(rangeSecs: range.rawValue, pingRecords: map)
        }
    }

    func nodeScalarSeries(uuid: String, metric: ChartMetric, range: ChartRange) -> [ScalarPoint] {
        let hist = nodeHistory(uuid: uuid, range: range)
        switch metric {
        case .rate:
            return []
        case .cpu:
            return history.nodeCPUSeries(uuid: uuid, rangeSecs: range.rawValue, backendHistory: hist)
        case .latency:
            return history.nodeLatencySeries(uuid: uuid, rangeSecs: range.rawValue, pingData: hist)
        case .loss:
            return history.nodeLossSeries(uuid: uuid, rangeSecs: range.rawValue, pingData: hist)
        }
    }

    var sharedChartMaxRate: Double {
        var peak: Double = 1024
        for p in aggregateChartSeries {
            peak = max(peak, p.up, p.down)
        }
        return peak * 1.15
    }

    func nodeMaxRate(points: [NetPoint]) -> Double {
        var peak: Double = 1024
        for p in points {
            peak = max(peak, p.up, p.down)
        }
        return peak * 1.15
    }
}
