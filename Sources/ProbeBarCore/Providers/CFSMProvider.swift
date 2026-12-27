import Foundation

/// CF-Server-Monitor (`huilang-me/CF-Server-Monitor`) provider.
///
/// Endpoints:
/// - `GET /api/config`      site title, version, public/Turnstile flags, custom carrier labels
/// - `GET /api/servers`     all visible servers + D1 latest metrics + DO `latestReportUpdates`
/// - `GET /api/history/all` per-server historical metrics with 8 probe ping/loss columns
/// - `GET /api/ws`          Durable Object push stream (`subscribe=all` + `subscribe` frame)
public enum CFSMProvider {
    public static let uuidPrefix = "cf:"
    public static let trafficPeriod = "本月"
    public static let onlineThresholdMs: UInt64 = 300_000
    public static let mib: UInt64 = 1024 * 1024
    public static let maxSubscribeIDs = 500

    public static let needsAppPassword =
        "HTTP 401：CF-Server-Monitor 为私有站点，请在设置中填写 App 访问口令（后台 → 安全设置 → App 访问口令）"
    public static let needsTurnstileBypass =
        "HTTP 403：站点开启了 Turnstile 人机验证，请在设置中填写 App 访问口令以跳过验证（后台 → 安全设置 → App 访问口令）"

    public struct SiteConfig: Sendable, Equatable {
        public let version: String
        public let siteTitle: String
        public let isPublic: Bool
        public let turnstileEnabled: Bool
        public let probeLabels: [String: String]

        public static let empty = SiteConfig(
            version: "",
            siteTitle: "",
            isPublic: true,
            turnstileEnabled: false,
            probeLabels: [:]
        )

        public func label(for key: String) -> String {
            if let custom = probeLabels[key], !custom.isEmpty {
                return custom
            }
            switch key {
            case "ct": return "电信"
            case "cu": return "联通"
            case "cm": return "移动"
            case "bd": return "BGP"
            case "node_1": return "Node 1"
            case "node_2": return "Node 2"
            case "node_3": return "Node 3"
            case "node_4": return "Node 4"
            default: return key.uppercased()
            }
        }
    }

    public enum ProbeMetric: Equatable, Sendable {
        case disabled
        case timeout
        case value(Double)

        public static func parse(_ raw: Any?) -> ProbeMetric {
            guard let raw else { return .disabled }
            if raw is NSNull { return .timeout }
            if let b = raw as? Bool {
                return b ? .disabled : .disabled
            }
            if let s = raw as? String {
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty || t.caseInsensitiveCompare("false") == .orderedSame {
                    return .disabled
                }
                if let v = Double(t), v.isFinite {
                    return .value(v)
                }
                return .disabled
            }
            if let n = raw as? NSNumber {
                // Distinguish JSON boolean `false` (CFBoolean) from numeric 0!
                if CFGetTypeID(n) == CFBooleanGetTypeID() {
                    return .disabled
                }
                let d = n.doubleValue
                return d.isFinite ? .value(d) : .disabled
            }
            return .disabled
        }
    }

    public struct ServerRecord: Sendable {
        public var id: String
        public var name: String
        public var serverGroup: String
        public var tags: String
        public var expireDate: String
        public var trafficLimit: String
        public var trafficCalcType: String
        public var sortOrder: Int
        public var cpu: Double
        public var netInSpeed: Double
        public var netOutSpeed: Double
        public var netRx: UInt64
        public var netTx: UInt64
        public var netRxMonthly: UInt64
        public var netTxMonthly: UInt64
        public var ramTotal: UInt64
        public var ramUsed: UInt64
        public var swapTotal: UInt64
        public var swapUsed: UInt64
        public var diskTotal: UInt64
        public var diskUsed: UInt64
        public var tcpConn: UInt64
        public var udpConn: UInt64
        public var region: String
        public var os: String
        public var arch: String
        public var loadAvg: String
        public var bootTime: UInt64
        public var lastUpdated: UInt64
        public var reportTimestamp: UInt64
        public var pings: [String: ProbeMetric]
        public var losses: [String: ProbeMetric]

        public var latestSeenMs: UInt64 {
            max(
                ProbeFormat.normalizeTimestampMs(reportTimestamp),
                ProbeFormat.normalizeTimestampMs(lastUpdated)
            )
        }

        public static let probeKeys = ["ct", "cu", "cm", "bd", "node_1", "node_2", "node_3", "node_4"]

        public static func from(dict: [String: Any]) -> ServerRecord? {
            let id = jsonString(dict["id"])
            guard !id.isEmpty else { return nil }
            var pings: [String: ProbeMetric] = [:]
            var losses: [String: ProbeMetric] = [:]
            for k in probeKeys {
                pings[k] = ProbeMetric.parse(dict["ping_\(k)"])
                losses[k] = ProbeMetric.parse(dict["loss_\(k)"])
            }
            return ServerRecord(
                id: id,
                name: jsonString(dict["name"]),
                serverGroup: jsonString(dict["server_group"]),
                tags: jsonString(dict["tags"]),
                expireDate: jsonString(dict["expire_date"]),
                trafficLimit: jsonString(dict["traffic_limit"]),
                trafficCalcType: jsonString(dict["traffic_calc_type"]),
                sortOrder: jsonInt(dict["sort_order"]),
                cpu: jsonDouble(dict["cpu"]),
                netInSpeed: jsonDouble(dict["net_in_speed"]),
                netOutSpeed: jsonDouble(dict["net_out_speed"]),
                netRx: jsonUInt64(dict["net_rx"]),
                netTx: jsonUInt64(dict["net_tx"]),
                netRxMonthly: jsonUInt64(dict["net_rx_monthly"]),
                netTxMonthly: jsonUInt64(dict["net_tx_monthly"]),
                ramTotal: jsonUInt64(dict["ram_total"]),
                ramUsed: jsonUInt64(dict["ram_used"]),
                swapTotal: jsonUInt64(dict["swap_total"]),
                swapUsed: jsonUInt64(dict["swap_used"]),
                diskTotal: jsonUInt64(dict["disk_total"]),
                diskUsed: jsonUInt64(dict["disk_used"]),
                tcpConn: jsonUInt64(dict["tcp_conn"]),
                udpConn: jsonUInt64(dict["udp_conn"]),
                region: jsonString(dict["region"]),
                os: jsonString(dict["os"]),
                arch: jsonString(dict["arch"]),
                loadAvg: jsonString(dict["load_avg"]),
                bootTime: jsonUInt64(dict["boot_time"]),
                lastUpdated: jsonUInt64(dict["last_updated"]),
                reportTimestamp: jsonUInt64(dict["report_timestamp"]),
                pings: pings,
                losses: losses
            )
        }

        public mutating func applyPatch(sampleTs: UInt64, data: [String: Any]) {
            if let v = optionalDouble(data["cpu"]) { cpu = v }
            if let v = optionalDouble(data["net_in_speed"]) { netInSpeed = v }
            if let v = optionalDouble(data["net_out_speed"]) { netOutSpeed = v }
            if let v = optionalUInt64(data["net_rx"]) { netRx = v }
            if let v = optionalUInt64(data["net_tx"]) { netTx = v }
            if let v = optionalUInt64(data["net_rx_monthly"]) { netRxMonthly = v }
            if let v = optionalUInt64(data["net_tx_monthly"]) { netTxMonthly = v }
            if let v = optionalUInt64(data["ram_total"]) { ramTotal = v }
            if let v = optionalUInt64(data["ram_used"]) { ramUsed = v }
            if let v = optionalUInt64(data["swap_total"]) { swapTotal = v }
            if let v = optionalUInt64(data["swap_used"]) { swapUsed = v }
            if let v = optionalUInt64(data["disk_total"]) { diskTotal = v }
            if let v = optionalUInt64(data["disk_used"]) { diskUsed = v }
            if let v = optionalUInt64(data["tcp_conn"]) { tcpConn = v }
            if let v = optionalUInt64(data["udp_conn"]) { udpConn = v }
            if let v = optionalString(data["region"]), !v.isEmpty { region = v }
            if let v = optionalString(data["os"]), !v.isEmpty { os = v }
            if let v = optionalString(data["arch"]), !v.isEmpty { arch = v }
            if let v = optionalString(data["load_avg"]), !v.isEmpty { loadAvg = v }
            if let v = optionalUInt64(data["boot_time"]), v > 0 { bootTime = v }

            for k in Self.probeKeys {
                if let rawPing = data["ping_\(k)"] {
                    pings[k] = ProbeMetric.parse(rawPing)
                }
                if let rawLoss = data["loss_\(k)"] {
                    losses[k] = ProbeMetric.parse(rawLoss)
                }
            }

            let payloadTs = optionalUInt64(data["last_updated"])
                ?? optionalUInt64(data["report_timestamp"])
                ?? optionalUInt64(data["timestamp"])
                ?? 0
            let ts = max(
                ProbeFormat.normalizeTimestampMs(sampleTs),
                ProbeFormat.normalizeTimestampMs(payloadTs)
            )
            if ts > lastUpdated {
                lastUpdated = ts
            }
        }
    }

    // MARK: - Sniffing & Parsing

    public static func sniffServers(_ data: Data) -> Bool {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }
        return obj["servers"] is [Any]
    }

    public static func parseConfig(_ data: Data) -> SiteConfig? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let isPublic = strictBool(obj["is_public"]),
              let turnstileEnabled = strictBool(obj["turnstile_enabled"])
        else { return nil }

        var labels: [String: String] = [:]
        for (field, key) in [
            ("custom_ct_name", "ct"),
            ("custom_cu_name", "cu"),
            ("custom_cm_name", "cm"),
            ("custom_bd_name", "bd"),
            ("node_1_name", "node_1"),
            ("node_2_name", "node_2"),
            ("node_3_name", "node_3"),
            ("node_4_name", "node_4"),
        ] {
            let v = jsonString(obj[field]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty { labels[key] = v }
        }
        return SiteConfig(
            version: jsonString(obj["version"]).trimmingCharacters(in: .whitespacesAndNewlines),
            siteTitle: jsonString(obj["site_title"]).trimmingCharacters(in: .whitespacesAndNewlines),
            isPublic: isPublic,
            turnstileEnabled: turnstileEnabled,
            probeLabels: labels
        )
    }

    public static func parseServersMap(_ data: Data) throws -> (servers: [String: ServerRecord], probeLabels: [String: String]) {
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rawServers = obj["servers"] as? [[String: Any]]
        else {
            throw ProbeError.message("解析 /api/servers 失败：响应缺少 servers 数组")
        }

        var map: [String: ServerRecord] = [:]
        for item in rawServers {
            if let rec = ServerRecord.from(dict: item) {
                map[rec.id] = rec
            }
        }

        if let updates = obj["latestReportUpdates"] as? [[String: Any]] {
            for upd in updates {
                let serverId = jsonString(upd["serverId"])
                guard var rec = map[serverId],
                      let samples = upd["samples"] as? [[String: Any]]
                else { continue }
                let reportTs = ProbeFormat.normalizeTimestampMs(jsonUInt64(upd["reportTs"]))
                let baseTs = rec.latestSeenMs
                for sample in samples {
                    let sTs = max(ProbeFormat.normalizeTimestampMs(jsonUInt64(sample["ts"])), reportTs)
                    guard let payload = sample["data"] as? [String: Any] else { continue }
                    if sTs == 0 || sTs >= baseTs {
                        rec.applyPatch(sampleTs: sTs, data: payload)
                    }
                }
                map[serverId] = rec
            }
        }

        var labels: [String: String] = [:]
        if let sys = obj["sysConfig"] as? [String: Any] {
            for (field, key) in [
                ("custom_ct_name", "ct"),
                ("custom_cu_name", "cu"),
                ("custom_cm_name", "cm"),
                ("custom_bd_name", "bd"),
                ("node_1_name", "node_1"),
                ("node_2_name", "node_2"),
                ("node_3_name", "node_3"),
                ("node_4_name", "node_4"),
            ] {
                let v = jsonString(sys[field]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !v.isEmpty { labels[key] = v }
            }
        }

        return (map, labels)
    }

    public static func applyWSMessage(_ text: String, onto servers: inout [String: ServerRecord]) -> Bool {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              jsonString(obj["type"]) == "batchUpdate",
              let updates = obj["updates"] as? [[String: Any]]
        else { return false }

        let fallbackTs = ProbeFormat.normalizeTimestampMs(jsonUInt64(obj["ts"]))
        var changed = false
        for upd in updates {
            let serverId = jsonString(upd["serverId"])
            guard var rec = servers[serverId],
                  let samples = upd["samples"] as? [[String: Any]]
            else { continue }
            for sample in samples {
                guard let payload = sample["data"] as? [String: Any] else { continue }
                let ts = max(ProbeFormat.normalizeTimestampMs(jsonUInt64(sample["ts"])), fallbackTs)
                rec.applyPatch(sampleTs: ts, data: payload)
                changed = true
            }
            servers[serverId] = rec
        }
        return changed
    }

    public static func splitTags(_ raw: String) -> [String] {
        raw.split { $0 == "," || $0 == "，" || $0 == ";" }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    public static func parseTrafficLimit(_ raw: String) -> UInt64 {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        var idx = trimmed.startIndex
        while idx < trimmed.endIndex, trimmed[idx].isASCII && (trimmed[idx].isNumber || trimmed[idx] == ".") {
            idx = trimmed.index(after: idx)
        }
        guard let num = Double(trimmed[..<idx]), num.isFinite, num > 0 else { return 0 }
        let unit = trimmed[idx...].trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let mult: Double
        if unit.hasPrefix("P") {
            mult = pow(1024.0, 5)
        } else if unit.hasPrefix("T") {
            mult = pow(1024.0, 4)
        } else if unit.hasPrefix("G") || unit.isEmpty {
            mult = pow(1024.0, 3)
        } else if unit.hasPrefix("M") {
            mult = pow(1024.0, 2)
        } else if unit.hasPrefix("K") {
            mult = 1024.0
        } else if unit == "B" {
            mult = 1.0
        } else {
            mult = pow(1024.0, 3)
        }
        let product = num * mult
        if product >= Double(UInt64.max) { return UInt64.max }
        return UInt64(max(0, product))
    }

    public static func calcTrafficUsed(calcType: String, rxMonthly: UInt64, txMonthly: UInt64) -> UInt64 {
        switch calcType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "dl", "down", "rx":
            return rxMonthly
        case "ul", "up", "tx":
            return txMonthly
        case "max":
            return max(rxMonthly, txMonthly)
        case "min":
            return min(rxMonthly, txMonthly)
        default:
            let (sum, overflow) = rxMonthly.addingReportingOverflow(txMonthly)
            return overflow ? UInt64.max : sum
        }
    }

    public static func toSnapshots(
        _ servers: [String: ServerRecord],
        config: SiteConfig,
        nowMs: UInt64 = ProbeFormat.nowMs()
    ) -> [NodeSnapshot] {
        let ordered = servers.values.sorted { lhs, rhs in
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
        return ordered.map { toSnapshot($0, config: config, nowMs: nowMs) }
    }

    public static func toSnapshot(
        _ s: ServerRecord,
        config: SiteConfig = .empty,
        nowMs: UInt64 = ProbeFormat.nowMs()
    ) -> NodeSnapshot {
        let lastSeen = s.latestSeenMs
        let hasMetrics = lastSeen > 0
        let online = hasMetrics && nowMs >= lastSeen ? (nowMs - lastSeen) < onlineThresholdMs : hasMetrics

        let bootMs = ProbeFormat.normalizeTimestampMs(s.bootTime)
        let uptimeSecs: UInt64 = (bootMs > 0 && nowMs >= bootMs) ? (nowMs - bootMs) / 1000 : 0

        var lats: [Double] = []
        var losses: [Double] = []
        var readings: [ProbeReading] = []

        for key in ServerRecord.probeKeys {
            let p = s.pings[key] ?? .disabled
            let l = s.losses[key] ?? .disabled
            switch p {
            case .disabled:
                continue
            case .timeout:
                if l != .disabled {
                    losses.append(1.0)
                    readings.append(ProbeReading(
                        id: key,
                        label: config.label(for: key),
                        latencyMs: nil,
                        lossPct: 100
                    ))
                }
            case .value(let ms) where ms >= 0:
                lats.append(ms)
                let lossPct: Double? = {
                    if case .value(let pct) = l { return min(max(pct, 0), 100) }
                    return nil
                }()
                losses.append((lossPct ?? 0) / 100.0)
                readings.append(ProbeReading(
                    id: key,
                    label: config.label(for: key),
                    latencyMs: ms,
                    lossPct: lossPct
                ))
            case .value:
                continue
            }
        }

        let latency = lats.isEmpty ? nil : lats.reduce(0, +) / Double(lats.count)
        let loss = losses.isEmpty ? nil : losses.reduce(0, +) / Double(losses.count)

        let trimmedName = s.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = trimmedName.isEmpty ? "节点 \(s.id.prefix(8))" : trimmedName
        let exp = s.expireDate.trimmingCharacters(in: .whitespacesAndNewlines)

        return NodeSnapshot(
            uuid: "\(uuidPrefix)\(s.id)",
            name: displayName,
            online: online,
            hasMetrics: hasMetrics,
            region: s.region.trimmingCharacters(in: .whitespacesAndNewlines),
            os: s.os.trimmingCharacters(in: .whitespacesAndNewlines),
            arch: s.arch.trimmingCharacters(in: .whitespacesAndNewlines),
            group: s.serverGroup.trimmingCharacters(in: .whitespacesAndNewlines),
            tags: splitTags(s.tags),
            sortOrder: s.sortOrder,
            latencyMs: latency,
            lossShare: loss,
            probes: readings,
            cpuUsage: s.cpu,
            ramUsed: s.ramUsed.multipliedReportingOverflow(by: mib).partialValue,
            ramTotal: s.ramTotal.multipliedReportingOverflow(by: mib).partialValue,
            swapUsed: s.swapUsed.multipliedReportingOverflow(by: mib).partialValue,
            swapTotal: s.swapTotal.multipliedReportingOverflow(by: mib).partialValue,
            diskUsed: s.diskUsed.multipliedReportingOverflow(by: mib).partialValue,
            diskTotal: s.diskTotal.multipliedReportingOverflow(by: mib).partialValue,
            netUp: s.netOutSpeed,
            netDown: s.netInSpeed,
            totalUp: s.netTx,
            totalDown: s.netRx,
            trafficLimit: parseTrafficLimit(s.trafficLimit),
            trafficUsed: calcTrafficUsed(
                calcType: s.trafficCalcType,
                rxMonthly: s.netRxMonthly,
                txMonthly: s.netTxMonthly
            ),
            trafficPeriod: trafficPeriod,
            expiredAt: exp.isEmpty ? nil : exp,
            tcp: s.tcpConn,
            udp: s.udpConn,
            uptimeSecs: uptimeSecs,
            loadAvg: s.loadAvg.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    // MARK: - HTTP Requests

    private static func authHeaders(credential: String) -> [String: String] {
        credential.isEmpty ? [:] : ["X-App-Password": credential]
    }

    public static func fetchServersData(
        client: ProbeHTTPClient,
        base: String,
        credential: String
    ) async throws -> Data {
        guard let url = URL(string: "\(base)/api/servers") else {
            throw ProbeError.message("无效的 /api/servers 地址")
        }
        let (status, data) = try await client.get(url: url, headers: authHeaders(credential: credential))
        if status == 401 {
            throw ProbeError.unauthorized(needsAppPassword)
        }
        if status == 403 {
            throw ProbeError.forbidden(needsTurnstileBypass)
        }
        guard (200..<300).contains(status) else {
            throw ProbeError.message("请求 /api/servers 失败：HTTP \(status)")
        }
        return data
    }

    public static func fetchConfig(client: ProbeHTTPClient, base: String) async -> SiteConfig? {
        guard let url = URL(string: "\(base)/api/config") else { return nil }
        guard let (status, data) = try? await client.get(url: url),
              (200..<300).contains(status)
        else { return nil }
        return parseConfig(data)
    }

    // MARK: - Full Historical Telemetry (`GET /api/history/all`)

    public static func fetchHistory(
        client: ProbeHTTPClient,
        base: String,
        credential: String,
        uuid: String,
        range: ChartRange
    ) async -> PingData? {
        guard uuid.hasPrefix(uuidPrefix) else { return nil }
        let rawId = String(uuid.dropFirst(uuidPrefix.count))
        guard let encoded = rawId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "\(base)/api/history/all?id=\(encoded)&hours=\(range.cfsmHoursParam)")
        else { return nil }
        guard let (status, data) = try? await client.get(url: url, headers: authHeaders(credential: credential)),
              (200..<300).contains(status)
        else { return nil }
        return parseHistoryPing(data)
    }

    public static func parseHistoryPing(_ data: Data) -> PingData {
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return .empty
        }
        let specs: [(String, String, UInt64)] = [
            ("ping_ct", "loss_ct", 1),
            ("ping_cu", "loss_cu", 2),
            ("ping_cm", "loss_cm", 3),
            ("ping_bd", "loss_bd", 4),
            ("ping_node_1", "loss_node_1", 5),
            ("ping_node_2", "loss_node_2", 6),
            ("ping_node_3", "loss_node_3", 7),
            ("ping_node_4", "loss_node_4", 8),
        ]
        var points: [PingPoint] = []
        var ratePoints: [NetPoint] = []
        var cpuPoints: [ScalarPoint] = []
        for row in rows {
            let ts = ProbeFormat.normalizeTimestampMs(jsonUInt64(row["timestamp"]))
            guard ts > 0 else { continue }

            if let cpu = optionalDouble(row["cpu"]) {
                cpuPoints.append(ScalarPoint(timestampMs: ts, value: min(max(cpu, 0), 100)))
            }
            let netIn = optionalDouble(row["net_in_speed"])
            let netOut = optionalDouble(row["net_out_speed"])
            if netIn != nil || netOut != nil {
                ratePoints.append(NetPoint(
                    timestampMs: ts,
                    up: max(0, netOut ?? 0),
                    down: max(0, netIn ?? 0),
                    online: true
                ))
            }

            for (pingKey, lossKey, taskId) in specs {
                let ping = ProbeMetric.parse(row[pingKey])
                let loss = ProbeMetric.parse(row[lossKey])
                switch ping {
                case .disabled:
                    continue
                case .timeout:
                    if loss == .disabled { continue }
                    points.append(PingPoint(timestampMs: ts, latencyMs: -1, taskId: taskId, lossShare: 1.0))
                case .value(let ms) where ms >= 0:
                    let share: Double = {
                        if case .value(let pct) = loss { return min(max(pct / 100.0, 0), 1) }
                        return 0
                    }()
                    points.append(PingPoint(timestampMs: ts, latencyMs: ms, taskId: taskId, lossShare: share))
                case .value:
                    continue
                }
            }
        }
        points.sort { $0.timestampMs < $1.timestampMs }
        ratePoints.sort { $0.timestampMs < $1.timestampMs }
        cpuPoints.sort { $0.timestampMs < $1.timestampMs }
        return PingData(
            points: points,
            summary: summarizePing(points),
            ratePoints: ratePoints,
            cpuPoints: cpuPoints
        )
    }

    // MARK: - Live Session (WS + Automatic HTTP Fallback)

    private actor SessionState {
        var servers: [String: ServerRecord]
        var config: SiteConfig
        var lastRx: Date
        var lastPublish: Date

        init(servers: [String: ServerRecord], config: SiteConfig) {
            self.servers = servers
            self.config = config
            let now = Date()
            self.lastRx = now
            self.lastPublish = now
        }

        func markRx() {
            lastRx = Date()
        }

        func applyWS(_ text: String) -> [NodeSnapshot]? {
            lastRx = Date()
            guard CFSMProvider.applyWSMessage(text, onto: &servers) else { return nil }
            lastPublish = Date()
            return CFSMProvider.toSnapshots(servers, config: config)
        }

        func mergeMetadata(fresh: [String: ServerRecord], labels: [String: String]) -> (snapshots: [NodeSnapshot], idsChanged: Bool, ids: [String]) {
            var merged: [String: ServerRecord] = [:]
            for (id, freshSrv) in fresh {
                if let old = servers[id], old.latestSeenMs > freshSrv.latestSeenMs {
                    var kept = old
                    kept.name = freshSrv.name
                    kept.serverGroup = freshSrv.serverGroup
                    kept.tags = freshSrv.tags
                    kept.expireDate = freshSrv.expireDate
                    kept.trafficLimit = freshSrv.trafficLimit
                    kept.trafficCalcType = freshSrv.trafficCalcType
                    kept.sortOrder = freshSrv.sortOrder
                    merged[id] = kept
                } else {
                    merged[id] = freshSrv
                }
            }
            let oldKeys = Set(servers.keys)
            let newKeys = Set(merged.keys)
            servers = merged
            if !labels.isEmpty {
                var mergedLabels = config.probeLabels
                for (k, v) in labels { mergedLabels[k] = v }
                config = SiteConfig(
                    version: config.version,
                    siteTitle: config.siteTitle,
                    isPublic: config.isPublic,
                    turnstileEnabled: config.turnstileEnabled,
                    probeLabels: mergedLabels
                )
            }
            lastPublish = Date()
            let ids = Array(merged.keys.prefix(maxSubscribeIDs))
            return (CFSMProvider.toSnapshots(servers, config: config), oldKeys != newKeys, ids)
        }

        func snapshotIfIdle(thresholdSecs: TimeInterval) -> [NodeSnapshot]? {
            guard Date().timeIntervalSince(lastPublish) >= thresholdSecs else { return nil }
            lastPublish = Date()
            return CFSMProvider.toSnapshots(servers, config: config)
        }

        func isIdleExpired(_ limit: TimeInterval) -> Bool {
            Date().timeIntervalSince(lastRx) >= limit
        }

        func subscribeIDs() -> [String] {
            Array(servers.keys.prefix(maxSubscribeIDs))
        }

        func currentSiteTitle() -> String {
            config.siteTitle
        }
    }

    public static func runSession(
        client: ProbeHTTPClient,
        base: String,
        settings: AppSettings,
        publish: @escaping @Sendable (MonitorSnapshot) async -> Void
    ) async throws {
        var config = await fetchConfig(client: client, base: base) ?? .empty

        while !Task.isCancelled {
            let initialData = try await fetchServersData(
                client: client,
                base: base,
                credential: settings.credential
            )
            let (servers, sysLabels) = try parseServersMap(initialData)
            if !sysLabels.isEmpty {
                var merged = config.probeLabels
                for (k, v) in sysLabels { merged[k] = v }
                config = SiteConfig(
                    version: config.version,
                    siteTitle: config.siteTitle,
                    isPublic: config.isPublic,
                    turnstileEnabled: config.turnstileEnabled,
                    probeLabels: merged
                )
            }
            await publish(MonitorSnapshot(
                backendOK: true,
                error: nil,
                provider: .cfsm,
                transport: .websocket,
                siteTitle: config.siteTitle,
                nodes: toSnapshots(servers, config: config)
            ))

            let startedAt = Date()
            let wsResult = await runWebSocketLoop(
                client: client,
                base: base,
                settings: settings,
                initialServers: servers,
                config: config,
                publish: publish
            )

            if Task.isCancelled { return }
            switch wsResult {
            case .cancelled:
                return
            case .reconnectWS:
                if Date().timeIntervalSince(startedAt) >= 30 {
                    continue
                }
                // Short-lived WS close: fall back to HTTP polling so we don't spin.
                try await runHTTPLoop(client: client, base: base, settings: settings, config: config, publish: publish)
                return
            case .fallbackHTTP:
                try await runHTTPLoop(client: client, base: base, settings: settings, config: config, publish: publish)
                return
            }
        }
    }

    private enum WSExit {
        case cancelled
        case reconnectWS
        case fallbackHTTP
    }

    private static func subscribePayload(ids: [String]) -> String {
        let obj: [String: Any] = ["type": "subscribe", "scope": "all", "ids": ids]
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let str = String(data: data, encoding: .utf8)
        else { return #"{"type":"subscribe","scope":"all","ids":[]}"# }
        return str
    }

    private static func runWebSocketLoop(
        client: ProbeHTTPClient,
        base: String,
        settings: AppSettings,
        initialServers: [String: ServerRecord],
        config: SiteConfig,
        publish: @escaping @Sendable (MonitorSnapshot) async -> Void
    ) async -> WSExit {
        guard let wsURL = try? ProbeFormat.websocketURL(base: base, path: "/api/ws?subscribe=all") else {
            return .fallbackHTTP
        }
        var headers: [String: String] = ["Origin": ProbeFormat.origin(of: base)]
        if !settings.credential.isEmpty {
            headers["X-App-Password"] = settings.credential
        }
        let wsTask = client.webSocketTask(url: wsURL, headers: headers)
        wsTask.resume()
        defer { wsTask.cancel(with: .goingAway, reason: nil) }

        let state = SessionState(servers: initialServers, config: config)
        let initialIDs = await state.subscribeIDs()
        if !initialIDs.isEmpty {
            do {
                try await wsTask.send(.string(subscribePayload(ids: initialIDs)))
            } catch {
                return .fallbackHTTP
            }
        }

        let statusTickSecs = max(3, min(settings.pollIntervalSecs, 15))
        let exit: WSExit = await withTaskGroup(of: WSExit.self) { group in
            // 1. Reader
            group.addTask {
                while !Task.isCancelled {
                    do {
                        let msg = try await wsTask.receive()
                        switch msg {
                        case .string(let text):
                            if let nodes = await state.applyWS(text) {
                                let title = await state.currentSiteTitle()
                                await publish(MonitorSnapshot(
                                    backendOK: true,
                                    error: nil,
                                    provider: .cfsm,
                                    transport: .websocket,
                                    siteTitle: title,
                                    nodes: nodes
                                ))
                            }
                        case .data(let raw):
                            if let text = String(data: raw, encoding: .utf8),
                               let nodes = await state.applyWS(text)
                            {
                                let title = await state.currentSiteTitle()
                                await publish(MonitorSnapshot(
                                    backendOK: true,
                                    error: nil,
                                    provider: .cfsm,
                                    transport: .websocket,
                                    siteTitle: title,
                                    nodes: nodes
                                ))
                            } else {
                                await state.markRx()
                            }
                        @unknown default:
                            await state.markRx()
                        }
                    } catch {
                        return Task.isCancelled ? .cancelled : .reconnectWS
                    }
                }
                return .cancelled
            }

            // 2. DO Hibernation auto-response ping every 25s
            group.addTask {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(25))
                    if Task.isCancelled { return .cancelled }
                    if await state.isIdleExpired(60) {
                        return .reconnectWS
                    }
                    do {
                        try await wsTask.send(.string(#"{"type":"ping"}"#))
                    } catch {
                        return .reconnectWS
                    }
                }
                return .cancelled
            }

            // 3. Metadata refresh every 120s
            group.addTask {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(120))
                    if Task.isCancelled { return .cancelled }
                    if let data = try? await fetchServersData(client: client, base: base, credential: settings.credential),
                       let (fresh, labels) = try? parseServersMap(data)
                    {
                        let (nodes, idsChanged, ids) = await state.mergeMetadata(fresh: fresh, labels: labels)
                        if idsChanged, !ids.isEmpty {
                            try? await wsTask.send(.string(subscribePayload(ids: ids)))
                        }
                        let title = await state.currentSiteTitle()
                        await publish(MonitorSnapshot(
                            backendOK: true,
                            error: nil,
                            provider: .cfsm,
                            transport: .websocket,
                            siteTitle: title,
                            nodes: nodes
                        ))
                    }
                }
                return .cancelled
            }

            // 4. Periodic liveness/uptime refresh
            group.addTask {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(statusTickSecs))
                    if Task.isCancelled { return .cancelled }
                    if let nodes = await state.snapshotIfIdle(thresholdSecs: TimeInterval(statusTickSecs)) {
                        let title = await state.currentSiteTitle()
                        await publish(MonitorSnapshot(
                            backendOK: true,
                            error: nil,
                            provider: .cfsm,
                            transport: .websocket,
                            siteTitle: title,
                            nodes: nodes
                        ))
                    }
                }
                return .cancelled
            }

            let first = await group.next() ?? .cancelled
            group.cancelAll()
            return first
        }
        return exit
    }

    private static func runHTTPLoop(
        client: ProbeHTTPClient,
        base: String,
        settings: AppSettings,
        config: SiteConfig,
        publish: @escaping @Sendable (MonitorSnapshot) async -> Void
    ) async throws {
        var cfg = config
        let interval = max(settings.pollIntervalSecs, 1)
        while !Task.isCancelled {
            let data = try await fetchServersData(client: client, base: base, credential: settings.credential)
            let (servers, labels) = try parseServersMap(data)
            if !labels.isEmpty {
                var merged = cfg.probeLabels
                for (k, v) in labels { merged[k] = v }
                cfg = SiteConfig(
                    version: cfg.version,
                    siteTitle: cfg.siteTitle,
                    isPublic: cfg.isPublic,
                    turnstileEnabled: cfg.turnstileEnabled,
                    probeLabels: merged
                )
            }
            await publish(MonitorSnapshot(
                backendOK: true,
                error: nil,
                provider: .cfsm,
                transport: .http,
                siteTitle: cfg.siteTitle,
                nodes: toSnapshots(servers, config: cfg)
            ))
            try? await Task.sleep(for: .seconds(interval))
        }
    }
}

// MARK: - Tolerant JSON Extraction Helpers (shared across providers)

func strictBool(_ raw: Any?) -> Bool? {
    guard let n = raw as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { return nil }
    return n.boolValue
}

func optionalString(_ raw: Any?) -> String? {
    if let s = raw as? String { return s }
    if let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.stringValue }
    return nil
}

func jsonString(_ raw: Any?) -> String {
    optionalString(raw) ?? ""
}

func optionalDouble(_ raw: Any?) -> Double? {
    if let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() {
        let d = n.doubleValue
        return d.isFinite ? d : nil
    }
    if let s = raw as? String, let d = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)), d.isFinite {
        return d
    }
    return nil
}

func jsonDouble(_ raw: Any?) -> Double {
    optionalDouble(raw) ?? 0
}

func optionalUInt64(_ raw: Any?) -> UInt64? {
    if let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() {
        let d = n.doubleValue
        if d.isFinite && d >= 0 {
            if d < Double(Int64.max) { return UInt64(n.uint64Value) }
            return UInt64(min(d, Double(UInt64.max)))
        }
        return nil
    }
    if let s = raw as? String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if let u = UInt64(t) { return u }
        if let d = Double(t), d.isFinite, d >= 0 {
            return UInt64(min(d, Double(UInt64.max)))
        }
    }
    return nil
}

func jsonUInt64(_ raw: Any?) -> UInt64 {
    optionalUInt64(raw) ?? 0
}

func jsonInt(_ raw: Any?) -> Int {
    if let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() {
        return n.intValue
    }
    if let s = raw as? String, let i = Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) {
        return i
    }
    return 0
}
