import Foundation

/// 极简探针 (`monitor-probe/monitor`) provider.
public enum MonitorProvider {
    public static let uuidPrefix = "m:"
    public static let trafficPeriod = "本月"
    public static let needsPublicPage = "站点未开启公开页；极简探针仅支持可匿名访问的公开站点"

    public static func parseFrame(_ data: Data) throws -> [NodeSnapshot] {
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rawNodes = obj["nodes"] as? [[String: Any]]
        else {
            throw ProbeError.message("解析极简探针 /api/nodes 失败")
        }
        return rawNodes.map { (item: [String: Any]) -> NodeSnapshot in
            let id = jsonInt(item["id"])
            let rawName = jsonString(item["name"]).trimmingCharacters(in: .whitespacesAndNewlines)
            let name = rawName.isEmpty ? "节点 \(id)" : rawName
            let online = strictBool(item["online"]) ?? false
            let country = jsonString(item["country"])
            let metrics = item["metrics"] as? [String: Any]
            let exp = jsonString(item["expires_at"]).trimmingCharacters(in: .whitespacesAndNewlines)

            return NodeSnapshot(
                uuid: "\(uuidPrefix)\(id)",
                name: name,
                online: online,
                hasMetrics: metrics != nil,
                region: country,
                os: jsonString(item["os"]),
                group: country,
                tags: [],
                cpuUsage: metrics.map { jsonDouble($0["cpu"]) } ?? 0,
                ramUsed: metrics.map { jsonUInt64($0["mem_used"]) } ?? 0,
                ramTotal: metrics.map { jsonUInt64($0["mem_total"]) } ?? 0,
                swapUsed: metrics.map { jsonUInt64($0["swap_used"]) } ?? 0,
                swapTotal: metrics.map { jsonUInt64($0["swap_total"]) } ?? 0,
                diskUsed: metrics.map { jsonUInt64($0["disk_used"]) } ?? 0,
                diskTotal: metrics.map { jsonUInt64($0["disk_total"]) } ?? 0,
                netUp: metrics.map { jsonDouble($0["net_tx"]) } ?? 0,
                netDown: metrics.map { jsonDouble($0["net_rx"]) } ?? 0,
                totalUp: jsonUInt64(item["total_tx"]),
                totalDown: jsonUInt64(item["total_rx"]),
                trafficLimit: jsonUInt64(item["traffic_limit"]),
                trafficUsed: jsonUInt64(item["month_used"]),
                trafficPeriod: trafficPeriod,
                expiredAt: exp.isEmpty ? nil : exp,
                tcp: metrics.map { jsonUInt64($0["tcp"]) } ?? 0,
                udp: metrics.map { jsonUInt64($0["udp"]) } ?? 0,
                uptimeSecs: metrics.map { jsonUInt64($0["uptime"]) } ?? 0
            )
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public static func fetchSiteName(client: ProbeHTTPClient, base: String) async -> String {
        guard let url = URL(string: "\(base)/api/me"),
              let (status, data) = try? await client.get(url: url),
              (200..<300).contains(status),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return "" }
        return jsonString(obj["site_name"]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func fetchPing(
        client: ProbeHTTPClient,
        base: String,
        uuid: String,
        hours: Int
    ) async -> PingData? {
        guard uuid.hasPrefix(uuidPrefix) else { return nil }
        let id = String(uuid.dropFirst(uuidPrefix.count))
        guard let url = URL(string: "\(base)/api/nodes/\(id)/metrics?hours=\(hours)&points=\(hours * 60)&series=ping"),
              let (status, data) = try? await client.get(url: url),
              (200..<300).contains(status),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }

        let rows = (obj["ping"] as? [[String: Any]]) ?? []
        let probes = (obj["probes"] as? [String: Any]) ?? [:]
        let lossMap = (obj["loss"] as? [String: Any]) ?? [:]

        var points: [PingPoint] = []
        var latestByTask: [UInt64: (ts: UInt64, lat: Double)] = [:]
        for row in rows {
            let taskId = jsonUInt64(row["task_id"])
            let tsSec = jsonUInt64(row["ts"])
            let lat = optionalDouble(row["latency"])
            let bucketLoss = optionalDouble(row["loss"])
            let lossShare: Double = {
                if let pct = bucketLoss { return min(max(pct / 100.0, 0), 1) }
                return lat == nil ? 1.0 : 0.0
            }()
            points.append(PingPoint(
                timestampMs: tsSec &* 1000,
                latencyMs: lat ?? -1.0,
                taskId: taskId,
                lossShare: lossShare
            ))
            if let lat {
                if let prev = latestByTask[taskId] {
                    if tsSec >= prev.ts { latestByTask[taskId] = (tsSec, lat) }
                } else {
                    latestByTask[taskId] = (tsSec, lat)
                }
            }
        }
        points.sort { $0.timestampMs < $1.timestampMs }

        let answered = latestByTask.values.map(\.lat)
        let latency = answered.isEmpty ? nil : answered.reduce(0, +) / Double(answered.count)
        var taskKeys = Array(probes.keys)
        if taskKeys.isEmpty {
            taskKeys = Array(Set(rows.map { String(jsonUInt64($0["task_id"])) }))
        }
        let loss: Double? = taskKeys.isEmpty
            ? nil
            : taskKeys.reduce(0.0) { acc, k in acc + jsonDouble(lossMap[k]) / 100.0 } / Double(taskKeys.count)

        return PingData(points: points, summary: PingSummary(latencyMs: latency, lossShare: loss))
    }

    public static func runSession(
        client: ProbeHTTPClient,
        base: String,
        settings: AppSettings,
        publish: @escaping @Sendable (MonitorSnapshot) async -> Void
    ) async throws {
        let siteName = await fetchSiteName(client: client, base: base)
        if settings.pollIntervalSecs <= 3 {
            if await runWSLoop(client: client, base: base, siteName: siteName, publish: publish) {
                return
            }
        }
        try await runHTTPLoop(client: client, base: base, settings: settings, siteName: siteName, publish: publish)
    }

    private static func runWSLoop(
        client: ProbeHTTPClient,
        base: String,
        siteName: String,
        publish: @escaping @Sendable (MonitorSnapshot) async -> Void
    ) async -> Bool {
        guard let wsURL = try? ProbeFormat.websocketURL(base: base, path: "/api/ws") else { return false }
        let wsTask = client.webSocketTask(url: wsURL, headers: ["Origin": ProbeFormat.origin(of: base)])
        wsTask.resume()
        defer { wsTask.cancel(with: .goingAway, reason: nil) }

        while !Task.isCancelled {
            do {
                let msg = try await wsTask.receive()
                let data: Data? = switch msg {
                case .string(let s): s.data(using: .utf8)
                case .data(let d): d
                @unknown default: nil
                }
                if let data, let nodes = try? parseFrame(data) {
                    await publish(MonitorSnapshot(
                        backendOK: true,
                        error: nil,
                        provider: .monitor,
                        transport: .websocket,
                        siteTitle: siteName,
                        nodes: nodes
                    ))
                }
            } catch {
                return Task.isCancelled
            }
        }
        return true
    }

    private static func runHTTPLoop(
        client: ProbeHTTPClient,
        base: String,
        settings: AppSettings,
        siteName: String,
        publish: @escaping @Sendable (MonitorSnapshot) async -> Void
    ) async throws {
        guard let url = URL(string: "\(base)/api/nodes") else {
            throw ProbeError.message("无效的 /api/nodes 地址")
        }
        let interval = max(settings.pollIntervalSecs, 1)
        while !Task.isCancelled {
            let (status, data) = try await client.get(url: url)
            if status == 401 { throw ProbeError.unauthorized(needsPublicPage) }
            guard (200..<300).contains(status) else {
                throw ProbeError.message("请求 /api/nodes 失败：HTTP \(status)")
            }
            let nodes = try parseFrame(data)
            await publish(MonitorSnapshot(
                backendOK: true,
                error: nil,
                provider: .monitor,
                transport: .http,
                siteTitle: siteName,
                nodes: nodes
            ))
            try? await Task.sleep(for: .seconds(interval))
        }
    }
}
