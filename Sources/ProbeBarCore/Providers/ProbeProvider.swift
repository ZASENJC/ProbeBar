import Foundation

public struct NodeOption: Identifiable, Equatable, Sendable {
    public var id: String { uuid }
    public let uuid: String
    public let name: String
    public let tags: [String]

    public init(uuid: String, name: String, tags: [String]) {
        self.uuid = uuid
        self.name = name
        self.tags = tags
    }
}

public struct ConnectionTestResult: Equatable, Sendable {
    public let provider: ProviderKind
    public let version: String
    public let siteTitle: String
    public let nodes: [NodeOption]

    public var summaryMessage: String {
        let meta = [siteTitle, version].filter { !$0.isEmpty }.joined(separator: " · ")
        if meta.isEmpty {
            return "连接成功（\(provider.label)），发现 \(nodes.count) 个节点"
        }
        return "连接成功（\(provider.label) · \(meta)），发现 \(nodes.count) 个节点"
    }
}

/// Shared backend detection, connection testing and provider dispatch.
public enum ProviderRouter {
    public static let unauthorizedUnknown =
        "后端返回 401：CF-Server-Monitor 私有站请填 App 访问口令；Komari 私有站请填 API Key；极简探针需开启公开页"

    /// Sniff a `/api/nodes` body for Komari or 极简探针.
    public static func sniffNodesEndpoint(_ data: Data) -> ProviderKind? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if obj["nodes"] is [Any] {
            return .monitor
        }
        if obj["status"] is String, obj["data"] != nil {
            return .komari
        }
        return nil
    }

    public static func resolveProvider(
        client: ProbeHTTPClient,
        settings: AppSettings,
        base: String
    ) async throws -> ProviderKind {
        switch settings.backendKind {
        case .cfsm: return .cfsm
        case .komari: return .komari
        case .monitor: return .monitor
        case .auto:
            // Probe CF-Server-Monitor `/api/servers` first when no `/api/nodes`
            // matches, or check `/api/servers` + `/api/config` cleanly.
            var cfsmError: ProbeError?
            do {
                let data = try await CFSMProvider.fetchServersData(
                    client: client,
                    base: base,
                    credential: settings.credential
                )
                if CFSMProvider.sniffServers(data) {
                    return .cfsm
                }
            } catch let err as ProbeError {
                if case .unauthorized = err, await CFSMProvider.fetchConfig(client: client, base: base) != nil {
                    throw err
                }
                if case .forbidden = err, await CFSMProvider.fetchConfig(client: client, base: base) != nil {
                    throw err
                }
                cfsmError = err
            } catch {
                // Continue probing `/api/nodes`.
            }

            if let nodesURL = URL(string: "\(base)/api/nodes") {
                let headers = settings.credential.isEmpty ? [:] : ["Authorization": "Bearer \(settings.credential)"]
                if let (status, data) = try? await client.get(url: nodesURL, headers: headers) {
                    if status == 401 {
                        throw ProbeError.unauthorized(unauthorizedUnknown)
                    }
                    if (200..<300).contains(status), let detected = sniffNodesEndpoint(data) {
                        return detected
                    }
                }
            }

            if let cfsmError {
                throw cfsmError
            }
            throw ProbeError.message("无法识别后端类型：未匹配 CF-Server-Monitor（/api/servers）、Komari 或极简探针（/api/nodes）")
        }
    }

    public static func testConnection(settings: AppSettings) async throws -> ConnectionTestResult {
        let s = settings.sanitized()
        let base = try ProbeFormat.normalizeBaseURL(s.backendURL)
        let client = ProbeHTTPClient(
            customUserAgent: s.customUserAgent,
            acceptInvalidCerts: s.acceptInvalidCerts,
            timeoutSecs: 8
        )
        let provider = try await resolveProvider(client: client, settings: s, base: base)
        switch provider {
        case .cfsm:
            let data = try await CFSMProvider.fetchServersData(client: client, base: base, credential: s.credential)
            guard CFSMProvider.sniffServers(data) else {
                throw ProbeError.message("响应不是 CF-Server-Monitor 的 /api/servers 格式")
            }
            let (map, _) = try CFSMProvider.parseServersMap(data)
            let config = await CFSMProvider.fetchConfig(client: client, base: base) ?? .empty
            let nodes = CFSMProvider.toSnapshots(map, config: config).map {
                NodeOption(uuid: $0.uuid, name: $0.name, tags: $0.tags)
            }
            return ConnectionTestResult(
                provider: .cfsm,
                version: config.version,
                siteTitle: config.siteTitle,
                nodes: nodes
            )
        case .komari:
            let map = try await KomariProvider.fetchNodes(client: client, base: base, apiKey: s.credential)
            let version = await KomariProvider.fetchVersion(client: client, base: base)
            let nodes = map.values
                .map { NodeOption(uuid: $0.uuid, name: $0.name, tags: $0.tags) }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return ConnectionTestResult(provider: .komari, version: version, siteTitle: "", nodes: nodes)
        case .monitor:
            guard let url = URL(string: "\(base)/api/nodes") else {
                throw ProbeError.message("无效的 /api/nodes 地址")
            }
            let (status, data) = try await client.get(url: url)
            if status == 401 { throw ProbeError.unauthorized(MonitorProvider.needsPublicPage) }
            guard (200..<300).contains(status) else {
                throw ProbeError.message("请求 /api/nodes 失败：HTTP \(status)")
            }
            let snaps = try MonitorProvider.parseFrame(data)
            let site = await MonitorProvider.fetchSiteName(client: client, base: base)
            let nodes = snaps.map { NodeOption(uuid: $0.uuid, name: $0.name, tags: $0.tags) }
            return ConnectionTestResult(provider: .monitor, version: "", siteTitle: site, nodes: nodes)
        }
    }

    public static func fetchHistory(
        provider: ProviderKind,
        client: ProbeHTTPClient,
        base: String,
        credential: String,
        uuid: String,
        range: ChartRange = .oneHour
    ) async -> PingData? {
        switch provider {
        case .cfsm:
            return await CFSMProvider.fetchHistory(
                client: client,
                base: base,
                credential: credential,
                uuid: uuid,
                range: range
            )
        case .komari:
            return await KomariProvider.fetchPing(
                client: client,
                base: base,
                apiKey: credential,
                uuid: uuid,
                hours: range.wholeHours
            )
        case .monitor:
            return await MonitorProvider.fetchPing(
                client: client,
                base: base,
                uuid: uuid,
                hours: range.wholeHours
            )
        }
    }

    public static func runSession(
        provider: ProviderKind,
        client: ProbeHTTPClient,
        base: String,
        settings: AppSettings,
        publish: @escaping @Sendable (MonitorSnapshot) async -> Void
    ) async throws {
        switch provider {
        case .cfsm:
            try await CFSMProvider.runSession(client: client, base: base, settings: settings, publish: publish)
        case .komari:
            try await KomariProvider.runSession(client: client, base: base, settings: settings, publish: publish)
        case .monitor:
            try await MonitorProvider.runSession(client: client, base: base, settings: settings, publish: publish)
        }
    }
}
