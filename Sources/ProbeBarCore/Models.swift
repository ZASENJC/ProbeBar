import Foundation

// MARK: - Settings

public enum BackendKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case auto
    case cfsm
    case komari
    case monitor

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: "自动检测"
        case .cfsm: "CF-Server-Monitor"
        case .komari: "Komari"
        case .monitor: "极简探针"
        }
    }
}

public enum ProviderKind: String, Codable, Sendable, Equatable {
    case cfsm
    case komari
    case monitor

    public var label: String {
        switch self {
        case .cfsm: "CF-Server-Monitor"
        case .komari: "Komari"
        case .monitor: "极简探针"
        }
    }

    public var pingConcurrency: Int {
        switch self {
        case .cfsm: 4
        case .komari: 8
        case .monitor: 1
        }
    }
}

public enum ThemeMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }
}

public enum NodeBadge: String, Codable, CaseIterable, Sendable, Identifiable {
    case tags
    case ping
    case net
    case expiry

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .tags: "标签"
        case .ping: "延迟与丢包"
        case .net: "网络速率"
        case .expiry: "到期时间"
        }
    }
}

public enum ChartRange: Int, Codable, CaseIterable, Sendable, Identifiable {
    case fiveMinutes = 300
    case fifteenMinutes = 900
    case oneHour = 3600
    case sixHours = 21_600
    case twelveHours = 43_200

    public var id: Int { rawValue }

    public var shortLabel: String {
        switch self {
        case .fiveMinutes: "5m"
        case .fifteenMinutes: "15m"
        case .oneHour: "1h"
        case .sixHours: "6h"
        case .twelveHours: "12h"
        }
    }

    public var displayName: String {
        switch self {
        case .fiveMinutes: "5 分钟"
        case .fifteenMinutes: "15 分钟"
        case .oneHour: "1 小时"
        case .sixHours: "6 小时"
        case .twelveHours: "12 小时"
        }
    }

    /// Whitelisted `hours` query value for CF-Server-Monitor `/api/history/all`.
    public var cfsmHoursParam: String {
        switch self {
        case .fiveMinutes: "0.167"
        case .fifteenMinutes: "0.5"
        case .oneHour: "1"
        case .sixHours: "6"
        case .twelveHours: "12"
        }
    }

    /// Integer hours query for Komari / Monitor ping history endpoints.
    public var wholeHours: Int {
        switch self {
        case .fiveMinutes, .fifteenMinutes, .oneHour: 1
        case .sixHours: 6
        case .twelveHours: 12
        }
    }
}

public enum ChartMetric: String, Codable, CaseIterable, Sendable, Identifiable {
    case rate
    case latency
    case loss
    case cpu

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .rate: "速率"
        case .latency: "延迟"
        case .loss: "丢包"
        case .cpu: "CPU"
        }
    }

    public var fullLabel: String {
        switch self {
        case .rate: "网络速率"
        case .latency: "网络延迟"
        case .loss: "丢包率"
        case .cpu: "CPU 占用"
        }
    }

    public var symbolName: String {
        switch self {
        case .rate: "arrow.up.arrow.down"
        case .latency: "timer"
        case .loss: "waveform.path.ecg"
        case .cpu: "cpu"
        }
    }
}

public enum PopoverHeightBounds {
    public static let minHeight: Double = 320
    public static let defaultHeight: Double = 540
    public static let hardMaxHeight: Double = 1100
    /// Vertical clearance kept between the popover bottom and Dock/screen edge,
    /// plus the popover arrow / bezel overhead.
    public static let screenMargin: Double = 36

    /// Clamp a desired popover height against both static bounds and the
    /// currently available vertical space below the menu bar.
    public static func clamp(_ proposed: Double, availableScreenHeight: Double? = nil) -> Double {
        let base = proposed.isFinite ? proposed : defaultHeight
        let upper: Double
        if let avail = availableScreenHeight, avail.isFinite {
            let screenCap = max(minHeight, avail - screenMargin)
            upper = min(hardMaxHeight, screenCap)
        } else {
            upper = hardMaxHeight
        }
        return min(max(base, minHeight), max(minHeight, upper))
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var backendURL: String
    public var backendKind: BackendKind
    /// CF-Server-Monitor `X-App-Password` or Komari Bearer API Key.
    public var credential: String
    /// Optional custom User-Agent for Cloudflare WAF rules.
    public var customUserAgent: String
    public var pollIntervalSecs: Int
    public var showMenuBarText: Bool
    public var cpuWarnPct: Double
    public var memWarnPct: Double
    public var acceptInvalidCerts: Bool
    public var chartRange: ChartRange
    public var theme: ThemeMode
    public var hiddenNodes: [String]
    public var nodeBadge: NodeBadge
    public var keepPopoverOpen: Bool
    public var popoverHeight: Double
    public var aggregateChartMetric: ChartMetric
    public var nodeChartMetrics: [String: ChartMetric]
    public var nodeChartRanges: [String: ChartRange]

    public static let `default` = AppSettings(
        backendURL: "",
        backendKind: .auto,
        credential: "",
        customUserAgent: "",
        pollIntervalSecs: 3,
        showMenuBarText: true,
        cpuWarnPct: 80,
        memWarnPct: 85,
        acceptInvalidCerts: false,
        chartRange: .fifteenMinutes,
        theme: .system,
        hiddenNodes: [],
        nodeBadge: .tags,
        keepPopoverOpen: false,
        popoverHeight: PopoverHeightBounds.defaultHeight,
        aggregateChartMetric: .rate,
        nodeChartMetrics: [:],
        nodeChartRanges: [:]
    )

    public init(
        backendURL: String = "",
        backendKind: BackendKind = .auto,
        credential: String = "",
        customUserAgent: String = "",
        pollIntervalSecs: Int = 3,
        showMenuBarText: Bool = true,
        cpuWarnPct: Double = 80,
        memWarnPct: Double = 85,
        acceptInvalidCerts: Bool = false,
        chartRange: ChartRange = .fifteenMinutes,
        theme: ThemeMode = .system,
        hiddenNodes: [String] = [],
        nodeBadge: NodeBadge = .tags,
        keepPopoverOpen: Bool = false,
        popoverHeight: Double = PopoverHeightBounds.defaultHeight,
        aggregateChartMetric: ChartMetric = .rate,
        nodeChartMetrics: [String: ChartMetric] = [:],
        nodeChartRanges: [String: ChartRange] = [:]
    ) {
        self.backendURL = backendURL
        self.backendKind = backendKind
        self.credential = credential
        self.customUserAgent = customUserAgent
        self.pollIntervalSecs = pollIntervalSecs
        self.showMenuBarText = showMenuBarText
        self.cpuWarnPct = cpuWarnPct
        self.memWarnPct = memWarnPct
        self.acceptInvalidCerts = acceptInvalidCerts
        self.chartRange = chartRange
        self.theme = theme
        self.hiddenNodes = hiddenNodes
        self.nodeBadge = nodeBadge
        self.keepPopoverOpen = keepPopoverOpen
        self.popoverHeight = popoverHeight
        self.aggregateChartMetric = aggregateChartMetric
        self.nodeChartMetrics = nodeChartMetrics
        self.nodeChartRanges = nodeChartRanges
    }

    public func sanitized() -> AppSettings {
        var copy = self
        copy.backendURL = backendURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while copy.backendURL.hasSuffix("/") {
            copy.backendURL.removeLast()
        }
        copy.credential = credential.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.customUserAgent = customUserAgent.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.pollIntervalSecs = min(max(pollIntervalSecs, 1), 60)
        copy.cpuWarnPct = min(max(cpuWarnPct, 1), 100)
        copy.memWarnPct = min(max(memWarnPct, 1), 100)
        copy.popoverHeight = PopoverHeightBounds.clamp(popoverHeight).rounded()

        var seen = Set<String>()
        copy.hiddenNodes = hiddenNodes
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
        return copy
    }

    public func connectionDiffers(from other: AppSettings) -> Bool {
        backendURL != other.backendURL
            || backendKind != other.backendKind
            || credential != other.credential
            || customUserAgent != other.customUserAgent
            || acceptInvalidCerts != other.acceptInvalidCerts
            || pollIntervalSecs != other.pollIntervalSecs
    }

    private enum CodingKeys: String, CodingKey {
        case backendURL
        case backendKind
        case credential
        case customUserAgent
        case pollIntervalSecs
        case showMenuBarText
        case cpuWarnPct
        case memWarnPct
        case acceptInvalidCerts
        case chartRange
        case theme
        case hiddenNodes
        case nodeBadge
        case keepPopoverOpen
        case popoverHeight
        case aggregateChartMetric
        case nodeChartMetrics
        case nodeChartRanges
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings.default
        backendURL = try c.decodeIfPresent(String.self, forKey: .backendURL) ?? d.backendURL
        backendKind = try c.decodeIfPresent(BackendKind.self, forKey: .backendKind) ?? d.backendKind
        credential = try c.decodeIfPresent(String.self, forKey: .credential) ?? d.credential
        customUserAgent = try c.decodeIfPresent(String.self, forKey: .customUserAgent) ?? d.customUserAgent
        pollIntervalSecs = try c.decodeIfPresent(Int.self, forKey: .pollIntervalSecs) ?? d.pollIntervalSecs
        showMenuBarText = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarText) ?? d.showMenuBarText
        cpuWarnPct = try c.decodeIfPresent(Double.self, forKey: .cpuWarnPct) ?? d.cpuWarnPct
        memWarnPct = try c.decodeIfPresent(Double.self, forKey: .memWarnPct) ?? d.memWarnPct
        acceptInvalidCerts = try c.decodeIfPresent(Bool.self, forKey: .acceptInvalidCerts) ?? d.acceptInvalidCerts
        chartRange = try c.decodeIfPresent(ChartRange.self, forKey: .chartRange) ?? d.chartRange
        theme = try c.decodeIfPresent(ThemeMode.self, forKey: .theme) ?? d.theme
        hiddenNodes = try c.decodeIfPresent([String].self, forKey: .hiddenNodes) ?? d.hiddenNodes
        nodeBadge = try c.decodeIfPresent(NodeBadge.self, forKey: .nodeBadge) ?? d.nodeBadge
        keepPopoverOpen = try c.decodeIfPresent(Bool.self, forKey: .keepPopoverOpen) ?? d.keepPopoverOpen
        popoverHeight = try c.decodeIfPresent(Double.self, forKey: .popoverHeight) ?? d.popoverHeight
        aggregateChartMetric = try c.decodeIfPresent(ChartMetric.self, forKey: .aggregateChartMetric) ?? d.aggregateChartMetric
        nodeChartMetrics = try c.decodeIfPresent([String: ChartMetric].self, forKey: .nodeChartMetrics) ?? d.nodeChartMetrics
        nodeChartRanges = try c.decodeIfPresent([String: ChartRange].self, forKey: .nodeChartRanges) ?? d.nodeChartRanges
    }
}

// MARK: - Ping & Quality Models

public struct ProbeReading: Equatable, Sendable, Identifiable {
    public let id: String
    public let label: String
    /// Milliseconds, or `nil` when the probe timed out.
    public let latencyMs: Double?
    /// Loss percentage 0...100, if available.
    public let lossPct: Double?

    public init(id: String, label: String, latencyMs: Double?, lossPct: Double?) {
        self.id = id
        self.label = label
        self.latencyMs = latencyMs
        self.lossPct = lossPct
    }
}

public struct PingPoint: Equatable, Sendable {
    /// Epoch milliseconds.
    public let timestampMs: UInt64
    /// Latency in ms; negative value represents a lost probe.
    public let latencyMs: Double
    /// Task / carrier identity.
    public let taskId: UInt64
    /// Share of lost probes in 0.0...1.0.
    public let lossShare: Double?

    public init(timestampMs: UInt64, latencyMs: Double, taskId: UInt64, lossShare: Double? = nil) {
        self.timestampMs = timestampMs
        self.latencyMs = latencyMs
        self.taskId = taskId
        self.lossShare = lossShare
    }
}

public struct PingSummary: Equatable, Sendable {
    /// Mean of each task's latest successful probe (ms).
    public let latencyMs: Double?
    /// Mean loss share over the window (0.0...1.0).
    public let lossShare: Double?

    public static let empty = PingSummary(latencyMs: nil, lossShare: nil)

    public init(latencyMs: Double?, lossShare: Double?) {
        self.latencyMs = latencyMs
        self.lossShare = lossShare
    }
}

public struct PingData: Equatable, Sendable {
    public let points: [PingPoint]
    public let summary: PingSummary
    /// Optional historical rate & CPU series fetched alongside ping records
    /// (populated natively by CF-Server-Monitor `/api/history/all`).
    public let ratePoints: [NetPoint]
    public let cpuPoints: [ScalarPoint]

    public static let empty = PingData(points: [], summary: .empty, ratePoints: [], cpuPoints: [])

    public init(
        points: [PingPoint],
        summary: PingSummary,
        ratePoints: [NetPoint] = [],
        cpuPoints: [ScalarPoint] = []
    ) {
        self.points = points
        self.summary = summary
        self.ratePoints = ratePoints
        self.cpuPoints = cpuPoints
    }
}

public struct HistoryCacheKey: Hashable, Sendable {
    public let uuid: String
    public let range: ChartRange

    public init(uuid: String, range: ChartRange) {
        self.uuid = uuid
        self.range = range
    }
}

public func summarizePing(_ points: [PingPoint]) -> PingSummary {
    var latestByTask: [UInt64: PingPoint] = [:]
    for p in points {
        if let existing = latestByTask[p.taskId] {
            if p.timestampMs >= existing.timestampMs {
                latestByTask[p.taskId] = p
            }
        } else {
            latestByTask[p.taskId] = p
        }
    }
    let okLatencies = latestByTask.values
        .map(\.latencyMs)
        .filter { $0.isFinite && $0 >= 0 }

    let latency: Double? = okLatencies.isEmpty
        ? nil
        : okLatencies.reduce(0, +) / Double(okLatencies.count)

    let loss: Double? = points.isEmpty
        ? nil
        : points.reduce(0.0) { acc, p in
            acc + (p.lossShare ?? (p.latencyMs < 0 ? 1.0 : 0.0))
        } / Double(points.count)

    return PingSummary(latencyMs: latency, lossShare: loss)
}

// MARK: - Node & Monitor Snapshots

public enum TransportMode: String, Sendable, Equatable {
    case websocket
    case http
    case disconnected

    public var label: String {
        switch self {
        case .websocket: "WS 实时"
        case .http: "HTTP 轮询"
        case .disconnected: "未连接"
        }
    }
}

public struct NodeSnapshot: Equatable, Sendable, Identifiable {
    public var id: String { uuid }
    public let uuid: String
    public let name: String
    public let online: Bool
    public let hasMetrics: Bool
    public let region: String
    public let os: String
    public let arch: String
    public let group: String
    public let tags: [String]
    public let sortOrder: Int
    public var latencyMs: Double?
    public var lossShare: Double?
    /// Per-probe live readings (e.g. CT/CU/CM/BGP on CF-Server-Monitor).
    public let probes: [ProbeReading]
    public let cpuUsage: Double
    public let ramUsed: UInt64
    public let ramTotal: UInt64
    public let swapUsed: UInt64
    public let swapTotal: UInt64
    public let diskUsed: UInt64
    public let diskTotal: UInt64
    /// Bytes/sec.
    public let netUp: Double
    /// Bytes/sec.
    public let netDown: Double
    /// Lifetime bytes.
    public let totalUp: UInt64
    /// Lifetime bytes.
    public let totalDown: UInt64
    /// Quota limit in bytes (0 = unlimited).
    public let trafficLimit: UInt64
    public let trafficUsed: UInt64
    public let trafficPeriod: String
    public let expiredAt: String?
    public let tcp: UInt64
    public let udp: UInt64
    public let uptimeSecs: UInt64
    public let loadAvg: String

    public init(
        uuid: String,
        name: String,
        online: Bool,
        hasMetrics: Bool = true,
        region: String = "",
        os: String = "",
        arch: String = "",
        group: String = "",
        tags: [String] = [],
        sortOrder: Int = 0,
        latencyMs: Double? = nil,
        lossShare: Double? = nil,
        probes: [ProbeReading] = [],
        cpuUsage: Double = 0,
        ramUsed: UInt64 = 0,
        ramTotal: UInt64 = 0,
        swapUsed: UInt64 = 0,
        swapTotal: UInt64 = 0,
        diskUsed: UInt64 = 0,
        diskTotal: UInt64 = 0,
        netUp: Double = 0,
        netDown: Double = 0,
        totalUp: UInt64 = 0,
        totalDown: UInt64 = 0,
        trafficLimit: UInt64 = 0,
        trafficUsed: UInt64 = 0,
        trafficPeriod: String = "",
        expiredAt: String? = nil,
        tcp: UInt64 = 0,
        udp: UInt64 = 0,
        uptimeSecs: UInt64 = 0,
        loadAvg: String = ""
    ) {
        self.uuid = uuid
        self.name = name
        self.online = online
        self.hasMetrics = hasMetrics
        self.region = region
        self.os = os
        self.arch = arch
        self.group = group
        self.tags = tags
        self.sortOrder = sortOrder
        self.latencyMs = latencyMs
        self.lossShare = lossShare
        self.probes = probes
        self.cpuUsage = cpuUsage
        self.ramUsed = ramUsed
        self.ramTotal = ramTotal
        self.swapUsed = swapUsed
        self.swapTotal = swapTotal
        self.diskUsed = diskUsed
        self.diskTotal = diskTotal
        self.netUp = netUp
        self.netDown = netDown
        self.totalUp = totalUp
        self.totalDown = totalDown
        self.trafficLimit = trafficLimit
        self.trafficUsed = trafficUsed
        self.trafficPeriod = trafficPeriod
        self.expiredAt = expiredAt
        self.tcp = tcp
        self.udp = udp
        self.uptimeSecs = uptimeSecs
        self.loadAvg = loadAvg
    }

    public var memPct: Double {
        ramTotal > 0 ? Double(ramUsed) / Double(ramTotal) * 100.0 : 0
    }

    public var diskPct: Double {
        diskTotal > 0 ? Double(diskUsed) / Double(diskTotal) * 100.0 : 0
    }

    public var trafficPct: Double {
        trafficLimit > 0 ? Double(trafficUsed) / Double(trafficLimit) * 100.0 : 0
    }
}

public struct MonitorSnapshot: Equatable, Sendable {
    public let backendOK: Bool
    public let error: String?
    public let provider: ProviderKind?
    public let transport: TransportMode
    public let siteTitle: String
    public var nodes: [NodeSnapshot]
    public let lastUpdateMs: UInt64

    public init(
        backendOK: Bool,
        error: String?,
        provider: ProviderKind? = nil,
        transport: TransportMode = .disconnected,
        siteTitle: String = "",
        nodes: [NodeSnapshot] = [],
        lastUpdateMs: UInt64 = ProbeFormat.nowMs()
    ) {
        self.backendOK = backendOK
        self.error = error
        self.provider = provider
        self.transport = transport
        self.siteTitle = siteTitle
        self.nodes = nodes
        self.lastUpdateMs = lastUpdateMs
    }

    public static func offline(_ message: String) -> MonitorSnapshot {
        MonitorSnapshot(
            backendOK: false,
            error: message,
            provider: nil,
            transport: .disconnected,
            nodes: [],
            lastUpdateMs: ProbeFormat.nowMs()
        )
    }
}

public struct FleetAggregate: Equatable, Sendable {
    public let online: Int
    public let total: Int
    public let cpu: Double
    public let memPct: Double
    public let ramUsed: UInt64
    public let ramTotal: UInt64
    public let netUp: Double
    public let netDown: Double
    public let totalUp: UInt64
    public let totalDown: UInt64
    public let avgLatencyMs: Double?
    public let avgLossPct: Double?

    public static let empty = FleetAggregate(
        online: 0, total: 0, cpu: 0, memPct: 0,
        ramUsed: 0, ramTotal: 0, netUp: 0, netDown: 0, totalUp: 0, totalDown: 0,
        avgLatencyMs: nil, avgLossPct: nil
    )

    public static func compute(from nodes: [NodeSnapshot]) -> FleetAggregate {
        let onlineNodes = nodes.filter(\.online)
        let reporting = onlineNodes.filter(\.hasMetrics)
        let denom = Double(max(reporting.count, 1))
        let ramUsed = reporting.reduce(0 as UInt64) { $0 &+ $1.ramUsed }
        let ramTotal = reporting.reduce(0 as UInt64) { $0 &+ $1.ramTotal }
        let memPct = ramTotal > 0 ? Double(ramUsed) / Double(ramTotal) * 100.0 : 0
        let lats = onlineNodes.compactMap(\.latencyMs).filter { $0.isFinite && $0 >= 0 }
        let losses = onlineNodes.compactMap(\.lossShare).filter { $0.isFinite && $0 >= 0 }
        return FleetAggregate(
            online: onlineNodes.count,
            total: nodes.count,
            cpu: reporting.reduce(0.0) { $0 + $1.cpuUsage } / denom,
            memPct: memPct,
            ramUsed: ramUsed,
            ramTotal: ramTotal,
            netUp: reporting.reduce(0.0) { $0 + $1.netUp },
            netDown: reporting.reduce(0.0) { $0 + $1.netDown },
            totalUp: reporting.reduce(0 as UInt64) { $0 &+ $1.totalUp },
            totalDown: reporting.reduce(0 as UInt64) { $0 &+ $1.totalDown },
            avgLatencyMs: lats.isEmpty ? nil : lats.reduce(0, +) / Double(lats.count),
            avgLossPct: losses.isEmpty ? nil : (losses.reduce(0, +) / Double(losses.count)) * 100.0
        )
    }
}

public enum StatusSeverity: Int, Equatable, Sendable {
    case ok = 0
    case warn = 1
    case err = 2
    case down = 3
}

public struct TrayIconState: Equatable, Sendable {
    public let severity: StatusSeverity
    public let hasOfflineBadge: Bool

    public static func evaluate(settings: AppSettings, snapshot: MonitorSnapshot) -> TrayIconState {
        guard snapshot.backendOK, !snapshot.nodes.isEmpty else {
            return TrayIconState(severity: .down, hasOfflineBadge: false)
        }
        let online = snapshot.nodes.filter(\.online)
        let offlineCount = snapshot.nodes.count - online.count
        guard !online.isEmpty else {
            return TrayIconState(severity: .err, hasOfflineBadge: false)
        }
        var severity: StatusSeverity = .ok
        let cpuErr = min(settings.cpuWarnPct + 15.0, 100.0)
        let memErr = min(settings.memWarnPct + 15.0, 100.0)
        for n in online where n.hasMetrics {
            let cpuS: StatusSeverity = n.cpuUsage >= cpuErr ? .err : (n.cpuUsage >= settings.cpuWarnPct ? .warn : .ok)
            let memS: StatusSeverity = n.memPct >= memErr ? .err : (n.memPct >= settings.memWarnPct ? .warn : .ok)
            if cpuS.rawValue > severity.rawValue { severity = cpuS }
            if memS.rawValue > severity.rawValue { severity = memS }
        }
        return TrayIconState(severity: severity, hasOfflineBadge: offlineCount > 0)
    }
}

// MARK: - In-Memory Telemetry History

public struct NetPoint: Equatable, Sendable, Identifiable {
    public var id: UInt64 { timestampMs }
    public let timestampMs: UInt64
    public let up: Double
    public let down: Double
    public let online: Bool

    public init(timestampMs: UInt64, up: Double, down: Double, online: Bool = true) {
        self.timestampMs = timestampMs
        self.up = up
        self.down = down
        self.online = online
    }

    public var date: Date {
        Date(timeIntervalSince1970: Double(timestampMs) / 1000.0)
    }
}

public struct ScalarPoint: Equatable, Sendable, Identifiable {
    public var id: UInt64 { timestampMs }
    public let timestampMs: UInt64
    public let value: Double

    public init(timestampMs: UInt64, value: Double) {
        self.timestampMs = timestampMs
        self.value = value
    }

    public var date: Date {
        Date(timeIntervalSince1970: Double(timestampMs) / 1000.0)
    }
}

public struct NodeFrameSample: Equatable, Sendable {
    public let up: Double
    public let down: Double
    public let cpu: Double
    public let latencyMs: Double?
    public let lossPct: Double?
    public let online: Bool
    public let hasMetrics: Bool

    public init(
        up: Double,
        down: Double,
        cpu: Double = 0,
        latencyMs: Double? = nil,
        lossPct: Double? = nil,
        online: Bool = true,
        hasMetrics: Bool = true
    ) {
        self.up = up
        self.down = down
        self.cpu = cpu
        self.latencyMs = latencyMs
        self.lossPct = lossPct
        self.online = online
        self.hasMetrics = hasMetrics
    }
}

public struct NetFrame: Equatable, Sendable {
    public let timestampMs: UInt64
    public let nodes: [String: NodeFrameSample]

    public init(timestampMs: UInt64, nodes: [String: NodeFrameSample]) {
        self.timestampMs = timestampMs
        self.nodes = nodes
    }
}

public struct NetHistoryBuffer: Sendable {
    public static let retentionMs: UInt64 = 12 * 3600 * 1000
    public static let maxFrames: Int = 30_000
    private var frames: [NetFrame] = []

    public init() {}

    public mutating func push(_ frame: NetFrame) {
        if let last = frames.last, frame.timestampMs < last.timestampMs {
            return
        }
        frames.append(frame)
        let cutoff = frame.timestampMs > Self.retentionMs ? frame.timestampMs - Self.retentionMs : 0
        if let firstValid = frames.firstIndex(where: { $0.timestampMs >= cutoff }), firstValid > 0 {
            frames.removeFirst(firstValid)
        }
        if frames.count > Self.maxFrames {
            frames.removeFirst(frames.count - Self.maxFrames)
        }
    }

    public mutating func clear() {
        frames.removeAll()
    }

    /// Bucket width chosen for aligning asynchronous multi-node backend history.
    private static func bucketWidthMs(for rangeSecs: Int) -> UInt64 {
        switch rangeSecs {
        case ...300: 15_000
        case ...900: 30_000
        case ...3600: 60_000
        case ...21_600: 300_000
        default: 600_000
        }
    }

    public func aggregateSeries(
        rangeSecs: Int,
        backendHistory: [String: PingData] = [:],
        nowMs: UInt64 = ProbeFormat.nowMs(),
        maxPoints: Int = 180
    ) -> [NetPoint] {
        let since = nowMs > UInt64(rangeSecs) * 1000 ? nowMs - UInt64(rangeSecs) * 1000 : 0
        let bucketMs = Self.bucketWidthMs(for: rangeSecs)

        // Bucket per-node backend historical rates first, then sum across nodes per bucket.
        var perBucketPerNode: [UInt64: [String: (upSum: Double, downSum: Double, count: Int)]] = [:]
        for (uuid, data) in backendHistory {
            for p in data.ratePoints where p.timestampMs >= since && p.timestampMs <= nowMs {
                let key = (p.timestampMs / bucketMs) * bucketMs
                var nodeMap = perBucketPerNode[key] ?? [:]
                var acc = nodeMap[uuid] ?? (0, 0, 0)
                acc.upSum += p.up
                acc.downSum += p.down
                acc.count += 1
                nodeMap[uuid] = acc
                perBucketPerNode[key] = nodeMap
            }
        }
        var out: [NetPoint] = perBucketPerNode.keys.sorted().map { key in
            let nodeMap = perBucketPerNode[key]!
            var totalUp = 0.0
            var totalDown = 0.0
            for acc in nodeMap.values where acc.count > 0 {
                totalUp += acc.upSum / Double(acc.count)
                totalDown += acc.downSum / Double(acc.count)
            }
            return NetPoint(timestampMs: key, up: totalUp, down: totalDown, online: true)
        }

        let lastHistTs = out.last?.timestampMs ?? 0
        for frame in frames where frame.timestampMs >= since && frame.timestampMs > lastHistTs {
            let up = frame.nodes.values.reduce(0.0) { $0 + ($1.online && $1.hasMetrics ? $1.up : 0) }
            let down = frame.nodes.values.reduce(0.0) { $0 + ($1.online && $1.hasMetrics ? $1.down : 0) }
            out.append(NetPoint(timestampMs: frame.timestampMs, up: up, down: down, online: true))
        }
        return Self.downsample(out, maxPoints: maxPoints)
    }

    public func nodeSeries(
        uuid: String,
        rangeSecs: Int,
        backendHistory: PingData? = nil,
        nowMs: UInt64 = ProbeFormat.nowMs(),
        maxPoints: Int = 180
    ) -> [NetPoint] {
        let since = nowMs > UInt64(rangeSecs) * 1000 ? nowMs - UInt64(rangeSecs) * 1000 : 0
        var out = (backendHistory?.ratePoints ?? []).filter { $0.timestampMs >= since && $0.timestampMs <= nowMs }
        let lastHistTs = out.last?.timestampMs ?? 0

        for frame in frames where frame.timestampMs >= since && frame.timestampMs > lastHistTs {
            guard let entry = frame.nodes[uuid] else { continue }
            let active = entry.online && entry.hasMetrics
            out.append(NetPoint(
                timestampMs: frame.timestampMs,
                up: active ? entry.up : 0,
                down: active ? entry.down : 0,
                online: entry.online
            ))
        }
        return Self.downsample(out, maxPoints: maxPoints)
    }

    public func aggregateCPUSeries(
        rangeSecs: Int,
        backendHistory: [String: PingData] = [:],
        nowMs: UInt64 = ProbeFormat.nowMs(),
        maxPoints: Int = 180
    ) -> [ScalarPoint] {
        let since = nowMs > UInt64(rangeSecs) * 1000 ? nowMs - UInt64(rangeSecs) * 1000 : 0
        let bucketMs = Self.bucketWidthMs(for: rangeSecs)

        var perBucketPerNode: [UInt64: [String: (sum: Double, count: Int)]] = [:]
        for (uuid, data) in backendHistory {
            for p in data.cpuPoints where p.timestampMs >= since && p.timestampMs <= nowMs {
                let key = (p.timestampMs / bucketMs) * bucketMs
                var nodeMap = perBucketPerNode[key] ?? [:]
                var acc = nodeMap[uuid] ?? (0, 0)
                acc.sum += p.value
                acc.count += 1
                nodeMap[uuid] = acc
                perBucketPerNode[key] = nodeMap
            }
        }
        var out: [ScalarPoint] = perBucketPerNode.keys.sorted().compactMap { key in
            let nodeMap = perBucketPerNode[key]!
            guard !nodeMap.isEmpty else { return nil }
            let mean = nodeMap.values.reduce(0.0) { $0 + ($1.count > 0 ? $1.sum / Double($1.count) : 0) } / Double(nodeMap.count)
            return ScalarPoint(timestampMs: key, value: min(max(mean, 0), 100))
        }

        let lastHistTs = out.last?.timestampMs ?? 0
        for frame in frames where frame.timestampMs >= since && frame.timestampMs > lastHistTs {
            let active = frame.nodes.values.filter { $0.online && $0.hasMetrics }
            guard !active.isEmpty else { continue }
            let mean = active.reduce(0.0) { $0 + $1.cpu } / Double(active.count)
            out.append(ScalarPoint(timestampMs: frame.timestampMs, value: min(max(mean, 0), 100)))
        }
        return Self.downsampleScalar(out, maxPoints: maxPoints)
    }

    public func nodeCPUSeries(
        uuid: String,
        rangeSecs: Int,
        backendHistory: PingData? = nil,
        nowMs: UInt64 = ProbeFormat.nowMs(),
        maxPoints: Int = 180
    ) -> [ScalarPoint] {
        let since = nowMs > UInt64(rangeSecs) * 1000 ? nowMs - UInt64(rangeSecs) * 1000 : 0
        var out = (backendHistory?.cpuPoints ?? []).filter { $0.timestampMs >= since && $0.timestampMs <= nowMs }
        let lastHistTs = out.last?.timestampMs ?? 0

        for frame in frames where frame.timestampMs >= since && frame.timestampMs > lastHistTs {
            guard let entry = frame.nodes[uuid], entry.online, entry.hasMetrics else { continue }
            out.append(ScalarPoint(timestampMs: frame.timestampMs, value: min(max(entry.cpu, 0), 100)))
        }
        return Self.downsampleScalar(out, maxPoints: maxPoints)
    }

    public func aggregateLatencySeries(
        rangeSecs: Int,
        pingRecords: [String: PingData],
        nowMs: UInt64 = ProbeFormat.nowMs(),
        maxPoints: Int = 180
    ) -> [ScalarPoint] {
        let since = nowMs > UInt64(rangeSecs) * 1000 ? nowMs - UInt64(rangeSecs) * 1000 : 0
        let bucketMs = Self.bucketWidthMs(for: rangeSecs)
        let allPingPoints = pingRecords.values.flatMap(\.points)
        var series = Self.bucketLatencyPoints(allPingPoints, since: since, bucketMs: bucketMs)
        let lastHistTs = series.last?.timestampMs ?? 0

        for frame in frames where frame.timestampMs >= since && frame.timestampMs > lastHistTs {
            let lats = frame.nodes.values.compactMap { $0.online ? $0.latencyMs : nil }.filter { $0.isFinite && $0 >= 0 }
            if !lats.isEmpty {
                let mean = lats.reduce(0, +) / Double(lats.count)
                series.append(ScalarPoint(timestampMs: frame.timestampMs, value: mean))
            }
        }
        return Self.downsampleScalar(series, maxPoints: maxPoints)
    }

    public func nodeLatencySeries(
        uuid: String,
        rangeSecs: Int,
        pingData: PingData?,
        nowMs: UInt64 = ProbeFormat.nowMs(),
        maxPoints: Int = 180
    ) -> [ScalarPoint] {
        let since = nowMs > UInt64(rangeSecs) * 1000 ? nowMs - UInt64(rangeSecs) * 1000 : 0
        let bucketMs = Self.bucketWidthMs(for: rangeSecs)
        var series = Self.bucketLatencyPoints(pingData?.points ?? [], since: since, bucketMs: bucketMs)
        let lastHistTs = series.last?.timestampMs ?? 0

        for frame in frames where frame.timestampMs >= since && frame.timestampMs > lastHistTs {
            if let entry = frame.nodes[uuid], entry.online, let lat = entry.latencyMs, lat.isFinite, lat >= 0 {
                series.append(ScalarPoint(timestampMs: frame.timestampMs, value: lat))
            }
        }
        return Self.downsampleScalar(series, maxPoints: maxPoints)
    }

    public func aggregateLossSeries(
        rangeSecs: Int,
        pingRecords: [String: PingData],
        nowMs: UInt64 = ProbeFormat.nowMs(),
        maxPoints: Int = 180
    ) -> [ScalarPoint] {
        let since = nowMs > UInt64(rangeSecs) * 1000 ? nowMs - UInt64(rangeSecs) * 1000 : 0
        let bucketMs = Self.bucketWidthMs(for: rangeSecs)
        let allPingPoints = pingRecords.values.flatMap(\.points)
        var series = Self.bucketLossPoints(allPingPoints, since: since, bucketMs: bucketMs)
        let lastHistTs = series.last?.timestampMs ?? 0

        for frame in frames where frame.timestampMs >= since && frame.timestampMs > lastHistTs {
            let losses = frame.nodes.values.compactMap { $0.online ? $0.lossPct : nil }.filter { $0.isFinite && $0 >= 0 }
            if !losses.isEmpty {
                let mean = losses.reduce(0, +) / Double(losses.count)
                series.append(ScalarPoint(timestampMs: frame.timestampMs, value: min(max(mean, 0), 100)))
            }
        }
        return Self.downsampleScalar(series, maxPoints: maxPoints)
    }

    public func nodeLossSeries(
        uuid: String,
        rangeSecs: Int,
        pingData: PingData?,
        nowMs: UInt64 = ProbeFormat.nowMs(),
        maxPoints: Int = 180
    ) -> [ScalarPoint] {
        let since = nowMs > UInt64(rangeSecs) * 1000 ? nowMs - UInt64(rangeSecs) * 1000 : 0
        let bucketMs = Self.bucketWidthMs(for: rangeSecs)
        var series = Self.bucketLossPoints(pingData?.points ?? [], since: since, bucketMs: bucketMs)
        let lastHistTs = series.last?.timestampMs ?? 0

        for frame in frames where frame.timestampMs >= since && frame.timestampMs > lastHistTs {
            if let entry = frame.nodes[uuid], entry.online, let loss = entry.lossPct, loss.isFinite, loss >= 0 {
                series.append(ScalarPoint(timestampMs: frame.timestampMs, value: min(max(loss, 0), 100)))
            }
        }
        return Self.downsampleScalar(series, maxPoints: maxPoints)
    }

    private static func bucketLatencyPoints(_ points: [PingPoint], since: UInt64, bucketMs: UInt64) -> [ScalarPoint] {
        var buckets: [UInt64: (sum: Double, count: Int)] = [:]
        for p in points where p.timestampMs >= since && p.latencyMs.isFinite && p.latencyMs >= 0 {
            let key = (p.timestampMs / bucketMs) * bucketMs
            var cur = buckets[key] ?? (0, 0)
            cur.sum += p.latencyMs
            cur.count += 1
            buckets[key] = cur
        }
        return buckets.keys.sorted().map { key in
            let v = buckets[key]!
            return ScalarPoint(timestampMs: key, value: v.sum / Double(v.count))
        }
    }

    private static func bucketLossPoints(_ points: [PingPoint], since: UInt64, bucketMs: UInt64) -> [ScalarPoint] {
        var buckets: [UInt64: (sum: Double, count: Int)] = [:]
        for p in points where p.timestampMs >= since {
            let share = p.lossShare ?? (p.latencyMs < 0 ? 1.0 : 0.0)
            guard share.isFinite else { continue }
            let key = (p.timestampMs / bucketMs) * bucketMs
            var cur = buckets[key] ?? (0, 0)
            cur.sum += min(max(share * 100.0, 0), 100)
            cur.count += 1
            buckets[key] = cur
        }
        return buckets.keys.sorted().map { key in
            let v = buckets[key]!
            return ScalarPoint(timestampMs: key, value: v.sum / Double(v.count))
        }
    }

    public static func downsample(_ points: [NetPoint], maxPoints: Int) -> [NetPoint] {
        guard points.count > maxPoints, maxPoints > 0 else { return points }
        let step = (points.count + maxPoints - 1) / maxPoints
        var out: [NetPoint] = []
        out.reserveCapacity(maxPoints)
        var idx = 0
        while idx < points.count {
            let end = min(idx + step, points.count)
            let slice = points[idx..<end]
            let count = Double(slice.count)
            let mid = slice[slice.index(slice.startIndex, offsetBy: slice.count / 2)].timestampMs
            let avgUp = slice.reduce(0.0) { $0 + $1.up } / count
            let avgDown = slice.reduce(0.0) { $0 + $1.down } / count
            let anyOnline = slice.contains(where: \.online)
            out.append(NetPoint(timestampMs: mid, up: avgUp, down: avgDown, online: anyOnline))
            idx = end
        }
        return out
    }

    public static func downsampleScalar(_ points: [ScalarPoint], maxPoints: Int) -> [ScalarPoint] {
        guard points.count > maxPoints, maxPoints > 0 else { return points }
        let step = (points.count + maxPoints - 1) / maxPoints
        var out: [ScalarPoint] = []
        out.reserveCapacity(maxPoints)
        var idx = 0
        while idx < points.count {
            let end = min(idx + step, points.count)
            let slice = points[idx..<end]
            let count = Double(slice.count)
            let mid = slice[slice.index(slice.startIndex, offsetBy: slice.count / 2)].timestampMs
            let avgVal = slice.reduce(0.0) { $0 + $1.value } / count
            out.append(ScalarPoint(timestampMs: mid, value: avgVal))
            idx = end
        }
        return out
    }
}

// MARK: - Formatting & URL Helpers

public enum ProbeFormat {
    public static func nowMs() -> UInt64 {
        UInt64(max(0, Date().timeIntervalSince1970 * 1000.0))
    }

    public static func normalizeBaseURL(_ raw: String) throws -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        guard !trimmed.isEmpty else {
            throw ProbeError.message("后端地址为空")
        }
        let withScheme = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let url = URL(string: withScheme),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty
        else {
            throw ProbeError.message("无法解析后端地址：\(trimmed)")
        }
        return withScheme
    }

    /// Standard web Origin without default `:80`/`:443` ports so it matches
    /// `${url.protocol}//${url.host}` on CF-Server-Monitor.
    public static func origin(of baseURL: String) -> String {
        guard let url = URL(string: baseURL),
              let scheme = url.scheme?.lowercased(),
              let host = url.host
        else { return baseURL }
        if let port = url.port {
            if (scheme == "https" && port == 443) || (scheme == "http" && port == 80) {
                return "\(scheme)://\(host)"
            }
            return "\(scheme)://\(host):\(port)"
        }
        return "\(scheme)://\(host)"
    }

    public static func websocketURL(base: String, path: String) throws -> URL {
        let normalized = try normalizeBaseURL(base)
        let wsBase: String
        if normalized.hasPrefix("https://") {
            wsBase = "wss://" + normalized.dropFirst("https://".count)
        } else if normalized.hasPrefix("http://") {
            wsBase = "ws://" + normalized.dropFirst("http://".count)
        } else {
            throw ProbeError.message("不支持的协议")
        }
        guard let url = URL(string: wsBase + path) else {
            throw ProbeError.message("无法构造 WebSocket 地址")
        }
        return url
    }

    public static func normalizeTimestampMs(_ ts: UInt64) -> UInt64 {
        if ts == 0 { return 0 }
        return ts < 10_000_000_000 ? ts &* 1000 : ts
    }

    /// Compact rate for the macOS menu bar two-line readout.
    public static func menuBarRate(_ bps: Double) -> String {
        let kb = 1024.0
        let mb = kb * 1024.0
        let gb = mb * 1024.0
        guard bps.isFinite, bps >= 0 else { return "0 B/s" }
        if bps < kb {
            return String(format: "%.0f B/s", bps)
        } else if bps < mb {
            return String(format: "%.0f KB/s", bps / kb)
        } else if bps < gb {
            let v = bps / mb
            return v < 100 ? String(format: "%.1f MB/s", v) : String(format: "%.0f MB/s", v)
        } else {
            let v = bps / gb
            return v < 100 ? String(format: "%.1f GB/s", v) : String(format: "%.0f GB/s", v)
        }
    }

    public static func rate(_ bps: Double) -> String {
        let kb = 1024.0
        let mb = kb * 1024.0
        let gb = mb * 1024.0
        guard bps.isFinite, bps >= 0 else { return "0 B/s" }
        if bps < kb {
            return String(format: "%.0f B/s", bps)
        } else if bps < mb {
            return String(format: "%.1f KB/s", bps / kb)
        } else if bps < gb {
            return String(format: "%.2f MB/s", bps / mb)
        } else {
            return String(format: "%.2f GB/s", bps / gb)
        }
    }

    public static func bytes(_ count: UInt64) -> String {
        let value = Double(count)
        let kb = 1024.0
        let mb = kb * 1024.0
        let gb = mb * 1024.0
        let tb = gb * 1024.0
        if value < kb {
            return "\(count) B"
        } else if value < mb {
            return String(format: "%.1f KB", value / kb)
        } else if value < gb {
            return String(format: "%.1f MB", value / mb)
        } else if value < tb {
            return String(format: "%.2f GB", value / gb)
        } else {
            return String(format: "%.2f TB", value / tb)
        }
    }

    public static func uptime(_ secs: UInt64) -> String {
        guard secs > 0 else { return "—" }
        let d = secs / 86_400
        let h = (secs % 86_400) / 3600
        let m = (secs % 3600) / 60
        if d > 0 {
            return "\(d)天\(h)小时"
        } else if h > 0 {
            return "\(h)小时\(m)分"
        } else {
            return "\(m)分钟"
        }
    }

    public static func remainingDays(expiredAt: String?, now: Date = Date()) -> Int? {
        guard let raw = expiredAt?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let prefix = String(raw.prefix(10))
        let parts = prefix.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]),
              let m = Int(parts[1]),
              let d = Int(parts[2])
        else { return nil }
        var comps = DateComponents()
        comps.year = y
        comps.month = m
        comps.day = d
        comps.hour = 23
        comps.minute = 59
        comps.second = 59
        guard let target = Calendar.current.date(from: comps) else { return nil }
        let diff = target.timeIntervalSince(now)
        return Int(ceil(diff / 86_400.0))
    }

    public static func expiryBadge(expiredAt: String?, now: Date = Date()) -> String {
        guard let days = remainingDays(expiredAt: expiredAt, now: now) else { return "—" }
        if days < 0 { return "已过期" }
        if days == 0 { return "今天到期" }
        if days > 3650 { return "长期" }
        return "\(days)天"
    }

    /// Convert ISO-3166 alpha-2 code (or existing emoji flag) into a flag emoji.
    public static func flagEmoji(for region: String) -> String {
        let trimmed = region.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "🌐" }
        // Already a regional-indicator flag emoji?
        let scalars = trimmed.unicodeScalars
        if scalars.count == 2 && scalars.allSatisfy({ (0x1F1E6...0x1F1FF).contains($0.value) }) {
            return trimmed
        }
        let upper = trimmed.uppercased()
        guard upper.count == 2,
              upper.unicodeScalars.allSatisfy({ (65...90).contains($0.value) })
        else { return "🌐" }
        let base: UInt32 = 127_397
        var out = ""
        for s in upper.unicodeScalars {
            if let scalar = UnicodeScalar(base + s.value) {
                out.unicodeScalars.append(scalar)
            }
        }
        return out.isEmpty ? "🌐" : out
    }

    /// Turn a 2-letter country code group name into localized Chinese name;
    /// keep arbitrary group names (like "香港生产") untouched.
    public static func groupDisplayName(_ group: String) -> String {
        let trimmed = group.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 2,
              trimmed.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) })
        else { return trimmed.isEmpty ? "未分组" : trimmed }
        let locale = Locale(identifier: "zh_Hans_CN")
        return locale.localizedString(forRegionCode: trimmed.uppercased()) ?? trimmed.uppercased()
    }
}

public enum ProbeError: Error, LocalizedError, Equatable, Sendable {
    case unauthorized(String)
    case forbidden(String)
    case message(String)

    public var errorDescription: String? {
        switch self {
        case .unauthorized(let m), .forbidden(let m), .message(let m):
            m
        }
    }
}
