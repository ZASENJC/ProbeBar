import Foundation

/// Komari (`komari-monitor/komari`) provider.
public enum KomariProvider {
    public static let trafficPeriod = "累计"
    public static let needsAPIKey = "HTTP 401：站点为私有模式，请在设置中填写 API Key（管理后台 → 设置 → API Key）"

    public struct ClientInfo: Sendable {
        public let uuid: String
        public let name: String
        public let region: String
        public let os: String
        public let arch: String
        public let group: String
        public let tags: [String]
        public let trafficLimit: UInt64
        public let trafficLimitType: String
        public let expiredAt: String?
    }

    public static func splitTags(_ raw: String) -> [String] {
        raw.split(separator: ";")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    public static func trafficUsed(limitType: String, totalUp: UInt64, totalDown: UInt64) -> UInt64 {
        switch limitType.lowercased() {
        case "sum":
            let (s, ov) = totalUp.addingReportingOverflow(totalDown)
            return ov ? UInt64.max : s
        case "min":
            return min(totalUp, totalDown)
        case "up":
            return totalUp
        case "down":
            return totalDown
        default:
            return max(totalUp, totalDown)
        }
    }

    public static func parseNodes(_ data: Data) throws -> [String: ClientInfo] {
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              jsonString(obj["status"]) == "success",
              let list = obj["data"] as? [[String: Any]]
        else {
            throw ProbeError.message("解析 Komari /api/nodes 失败")
        }
        var out: [String: ClientInfo] = [:]
        for item in list {
            let uuid = jsonString(item["uuid"])
            guard !uuid.isEmpty else { continue }
            let rawName = jsonString(item["name"]).trimmingCharacters(in: .whitespacesAndNewlines)
            let name = rawName.isEmpty ? "节点 \(uuid.prefix(8))" : rawName
            let exp = jsonString(item["expired_at"] ?? item["expiredAt"]).trimmingCharacters(in: .whitespacesAndNewlines)
            out[uuid] = ClientInfo(
                uuid: uuid,
                name: name,
                region: jsonString(item["region"]),
                os: jsonString(item["os"] ?? item["osAlias"] ?? item["osName"]),
                arch: jsonString(item["arch"]),
                group: jsonString(item["group"]),
                tags: splitTags(jsonString(item["tags"])),
                trafficLimit: jsonUInt64(item["traffic_limit"] ?? item["trafficLimit"]),
                trafficLimitType: jsonString(item["traffic_limit_type"] ?? item["trafficLimitType"]),
                expiredAt: exp.isEmpty ? nil : exp
            )
        }
        return out
    }

    public static func snapshot(info: ClientInfo, online: Bool, report: [String: Any]?) -> NodeSnapshot {
        let r = report ?? [:]
        let cpu = (r["cpu"] as? [String: Any]).map { jsonDouble($0["usage"]) } ?? 0
        let ram = r["ram"] as? [String: Any]
        let swap = r["swap"] as? [String: Any]
        let disk = r["disk"] as? [String: Any]
        let net = r["network"] as? [String: Any]
        let conns = r["connections"] as? [String: Any]
        let totalUp = net.map { jsonUInt64($0["totalUp"] ?? $0["total_up"]) } ?? 0
        let totalDown = net.map { jsonUInt64($0["totalDown"] ?? $0["total_down"]) } ?? 0

        return NodeSnapshot(
            uuid: info.uuid,
            name: info.name,
            online: online,
            hasMetrics: true,
            region: info.region,
            os: info.os,
            arch: info.arch,
            group: info.group,
            tags: info.tags,
            cpuUsage: cpu,
            ramUsed: ram.map { jsonUInt64($0["used"]) } ?? 0,
            ramTotal: ram.map { jsonUInt64($0["total"]) } ?? 0,
            swapUsed: swap.map { jsonUInt64($0["used"]) } ?? 0,
            swapTotal: swap.map { jsonUInt64($0["total"]) } ?? 0,
            diskUsed: disk.map { jsonUInt64($0["used"]) } ?? 0,
            diskTotal: disk.map { jsonUInt64($0["total"]) } ?? 0,
            netUp: net.map { jsonDouble($0["up"]) } ?? 0,
            netDown: net.map { jsonDouble($0["down"]) } ?? 0,
            totalUp: totalUp,
            totalDown: totalDown,
            trafficLimit: info.trafficLimit,
            trafficUsed: trafficUsed(limitType: info.trafficLimitType, totalUp: totalUp, totalDown: totalDown),
            trafficPeriod: trafficPeriod,
            expiredAt: info.expiredAt,
            tcp: conns.map { jsonUInt64($0["tcp"]) } ?? 0,
            udp: conns.map { jsonUInt64($0["udp"]) } ?? 0,
            uptimeSecs: jsonUInt64(r["uptime"])
        )
    }

    public static func fetchNodes(client: ProbeHTTPClient, base: String, apiKey: String) async throws -> [String: ClientInfo] {
        guard let url = URL(string: "\(base)/api/nodes") else {
            throw ProbeError.message("无效的 /api/nodes 地址")
        }
        let headers = apiKey.isEmpty ? [:] : ["Authorization": "Bearer \(apiKey)"]
        let (status, data) = try await client.get(url: url, headers: headers)
        if status == 401 { throw ProbeError.unauthorized(needsAPIKey) }
        guard (200..<300).contains(status) else {
            throw ProbeError.message("请求 /api/nodes 失败：HTTP \(status)")
        }
        return try parseNodes(data)
    }

    public static func fetchVersion(client: ProbeHTTPClient, base: String) async -> String {
        guard let url = URL(string: "\(base)/api/version"),
              let (status, data) = try? await client.get(url: url),
              (200..<300).contains(status),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return "" }
        return jsonString(obj["version"])
    }

    public static func fetchPing(
        client: ProbeHTTPClient,
        base: String,
        apiKey: String,
        uuid: String,
        hours: Int
    ) async -> PingData? {
        guard let encoded = uuid.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "\(base)/api/records/ping?uuid=\(encoded)&hours=\(hours)")
        else { return nil }
        let headers = apiKey.isEmpty ? [:] : ["Authorization": "Bearer \(apiKey)"]
        guard let (status, data) = try? await client.get(url: url, headers: headers),
              (200..<300).contains(status),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let inner = obj["data"] as? [String: Any],
              let records = inner["records"] as? [[String: Any]]
        else { return nil }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoPlain = ISO8601DateFormatter()

        var points: [PingPoint] = []
        for r in records {
            guard let v = optionalDouble(r["value"]) else { continue }
            let taskId = jsonUInt64(r["task_id"])
            let timeStr = jsonString(r["time"])
            guard let date = iso.date(from: timeStr) ?? isoPlain.date(from: timeStr) else { continue }
            let ts = UInt64(max(0, date.timeIntervalSince1970 * 1000))
            points.append(PingPoint(timestampMs: ts, latencyMs: v, taskId: taskId, lossShare: v < 0 ? 1.0 : 0.0))
        }
        points.sort { $0.timestampMs < $1.timestampMs }
        return PingData(points: points, summary: summarizePing(points))
    }

    public static func runSession(
        client: ProbeHTTPClient,
        base: String,
        settings: AppSettings,
        publish: @escaping @Sendable (MonitorSnapshot) async -> Void
    ) async throws {
        // When an API Key is configured, use authenticated REST polling so
        // hidden nodes are included (Komari's legacy WS filters by session cookie).
        if settings.credential.isEmpty {
            if await runWSLoop(client: client, base: base, settings: settings, publish: publish) {
                return
            }
        }
        try await runHTTPLoop(client: client, base: base, settings: settings, publish: publish)
    }

    private static func runWSLoop(
        client: ProbeHTTPClient,
        base: String,
        settings: AppSettings,
        publish: @escaping @Sendable (MonitorSnapshot) async -> Void
    ) async -> Bool {
        guard let wsURL = try? ProbeFormat.websocketURL(base: base, path: "/api/clients") else { return false }
        var nodes = (try? await fetchNodes(client: client, base: base, apiKey: settings.credential)) ?? [:]
        var lastNodesAt = Date()

        let wsTask = client.webSocketTask(url: wsURL, headers: ["Origin": ProbeFormat.origin(of: base)])
        wsTask.resume()
        defer { wsTask.cancel(with: .goingAway, reason: nil) }

        let interval = max(settings.pollIntervalSecs, 1)
        while !Task.isCancelled {
            if Date().timeIntervalSince(lastNodesAt) >= 60 {
                if let refreshed = try? await fetchNodes(client: client, base: base, apiKey: settings.credential) {
                    nodes = refreshed
                }
                lastNodesAt = Date()
            }
            do {
                try await wsTask.send(.string("get"))
                let msg = try await wsTask.receive()
                let text: String? = switch msg {
                case .string(let s): s
                case .data(let d): String(data: d, encoding: .utf8)
                @unknown default: nil
                }
                if let text, let data = text.data(using: .utf8),
                   let env = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let payload = env["data"] as? [String: Any]
                {
                    let onlineSet = Set((payload["online"] as? [String]) ?? [])
                    let liveMap = (payload["data"] as? [String: [String: Any]]) ?? [:]
                    let snaps: [NodeSnapshot] = nodes.values
                        .map { (info: ClientInfo) -> NodeSnapshot in
                            let online = onlineSet.contains(info.uuid)
                            return snapshot(info: info, online: online, report: liveMap[info.uuid])
                        }
                        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                    await publish(MonitorSnapshot(
                        backendOK: true,
                        error: nil,
                        provider: .komari,
                        transport: .websocket,
                        nodes: snaps
                    ))
                }
            } catch {
                return Task.isCancelled
            }
            try? await Task.sleep(for: .seconds(interval))
        }
        return true
    }

    private static func runHTTPLoop(
        client: ProbeHTTPClient,
        base: String,
        settings: AppSettings,
        publish: @escaping @Sendable (MonitorSnapshot) async -> Void
    ) async throws {
        var nodes = try await fetchNodes(client: client, base: base, apiKey: settings.credential)
        var lastNodesAt = Date()
        let interval = max(settings.pollIntervalSecs, 1)
        let headers = settings.credential.isEmpty ? [:] : ["Authorization": "Bearer \(settings.credential)"]

        while !Task.isCancelled {
            if Date().timeIntervalSince(lastNodesAt) >= 60 {
                nodes = try await fetchNodes(client: client, base: base, apiKey: settings.credential)
                lastNodesAt = Date()
            }
            let currentNodes = Array(nodes.values)
            let snaps: [NodeSnapshot] = await withTaskGroup(of: NodeSnapshot.self) { group in
                for info in currentNodes {
                    group.addTask {
                        guard let encoded = info.uuid.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                              let url = URL(string: "\(base)/api/recent/\(encoded)"),
                              let (status, data) = try? await client.get(url: url, headers: headers),
                              (200..<300).contains(status),
                              let env = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                              let reports = env["data"] as? [[String: Any]],
                              let latest = reports.last
                        else {
                            return snapshot(info: info, online: false, report: nil)
                        }
                        return snapshot(info: info, online: true, report: latest)
                    }
                }
                var collected: [NodeSnapshot] = []
                for await snap in group { collected.append(snap) }
                return collected.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            }
            await publish(MonitorSnapshot(
                backendOK: true,
                error: nil,
                provider: .komari,
                transport: .http,
                nodes: snaps
            ))
            try? await Task.sleep(for: .seconds(interval))
        }
    }
}
