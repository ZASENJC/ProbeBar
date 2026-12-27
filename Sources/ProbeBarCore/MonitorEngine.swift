import Foundation

public struct EngineUpdate: Sendable {
    public let snapshot: MonitorSnapshot
    public let history: NetHistoryBuffer
    public let pingRecords: [String: PingData]
}

/// Background monitoring engine coordinating live WS/HTTP sessions, automatic
/// reconnect backoff, in-memory network history, and 1-hour ping cache refresh.
public actor MonitorEngine {
    private var settings: AppSettings
    private var currentProvider: ProviderKind?
    private var snapshot: MonitorSnapshot = .offline("正在连接后端…")
    private var history = NetHistoryBuffer()
    private var pingRecords: [String: PingData] = [:]

    private var sessionTask: Task<Void, Never>?
    private var pingTask: Task<Void, Never>?
    private let onUpdate: @Sendable (EngineUpdate) async -> Void

    public init(
        settings: AppSettings,
        onUpdate: @escaping @Sendable (EngineUpdate) async -> Void
    ) {
        self.settings = settings.sanitized()
        self.onUpdate = onUpdate
    }

    public func start() {
        restartLoops(clearHistory: false)
    }

    public func stop() {
        sessionTask?.cancel()
        pingTask?.cancel()
        sessionTask = nil
        pingTask = nil
    }

    public func updateSettings(_ newSettings: AppSettings) {
        let clean = newSettings.sanitized()
        let needsReconnect = clean.connectionDiffers(from: settings)
        let targetChanged = clean.backendURL != settings.backendURL
            || clean.backendKind != settings.backendKind
            || clean.credential != settings.credential
            || clean.customUserAgent != settings.customUserAgent
        settings = clean
        if needsReconnect {
            restartLoops(clearHistory: targetChanged)
        }
    }

    public func reconnectNow() {
        restartLoops(clearHistory: false)
    }

    private func restartLoops(clearHistory: Bool) {
        sessionTask?.cancel()
        pingTask?.cancel()

        if clearHistory {
            history.clear()
            pingRecords.removeAll()
            currentProvider = nil
            snapshot = .offline(settings.backendURL.isEmpty ? "未配置后端地址，请在设置中填写" : "正在连接后端…")
            let update = EngineUpdate(snapshot: snapshot, history: history, pingRecords: pingRecords)
            Task { await onUpdate(update) }
        }

        let capturedSettings = settings
        sessionTask = Task { [weak self] in
            await self?.runMonitorLoop(settings: capturedSettings)
        }
        pingTask = Task { [weak self] in
            await self?.runPingLoop()
        }
    }

    private func runMonitorLoop(settings: AppSettings) async {
        while !Task.isCancelled {
            if settings.backendURL.isEmpty {
                await emitError("未配置后端地址，请在设置中填写")
                return
            }
            let client = ProbeHTTPClient(
                customUserAgent: settings.customUserAgent,
                acceptInvalidCerts: settings.acceptInvalidCerts,
                timeoutSecs: 10
            )
            do {
                let base = try ProbeFormat.normalizeBaseURL(settings.backendURL)
                let provider = try await ProviderRouter.resolveProvider(
                    client: client,
                    settings: settings,
                    base: base
                )
                currentProvider = provider
                try await ProviderRouter.runSession(
                    provider: provider,
                    client: client,
                    base: base,
                    settings: settings
                ) { [weak self] snap in
                    await self?.handleSnapshot(snap)
                }
            } catch is CancellationError {
                return
            } catch {
                if Task.isCancelled { return }
                await emitError(error.localizedDescription)
            }
            try? await Task.sleep(for: .seconds(5))
        }
    }

    private func handleSnapshot(_ incoming: MonitorSnapshot) async {
        var snap = incoming
        for i in snap.nodes.indices {
            if let cached = pingRecords[snap.nodes[i].uuid], cached.summary != .empty {
                snap.nodes[i].latencyMs = cached.summary.latencyMs
                snap.nodes[i].lossShare = cached.summary.lossShare
            }
        }
        snapshot = snap
        var frameNodes: [String: NodeFrameSample] = [:]
        frameNodes.reserveCapacity(snap.nodes.count)
        for n in snap.nodes {
            frameNodes[n.uuid] = NodeFrameSample(
                up: n.hasMetrics ? n.netUp : 0,
                down: n.hasMetrics ? n.netDown : 0,
                cpu: n.hasMetrics ? n.cpuUsage : 0,
                latencyMs: n.latencyMs,
                lossPct: n.lossShare.map { $0 * 100.0 },
                online: n.online,
                hasMetrics: n.hasMetrics
            )
        }
        history.push(NetFrame(timestampMs: snap.lastUpdateMs, nodes: frameNodes))
        let update = EngineUpdate(snapshot: snap, history: history, pingRecords: pingRecords)
        await onUpdate(update)
    }

    private func emitError(_ message: String) async {
        let snap = MonitorSnapshot(
            backendOK: false,
            error: message,
            provider: currentProvider,
            transport: .disconnected,
            siteTitle: snapshot.siteTitle,
            nodes: snapshot.nodes,
            lastUpdateMs: ProbeFormat.nowMs()
        )
        snapshot = snap
        let update = EngineUpdate(snapshot: snap, history: history, pingRecords: pingRecords)
        await onUpdate(update)
    }

    private func runPingLoop() async {
        while !Task.isCancelled {
            let fetched = await refreshPingCache()
            let waitSecs = fetched ? 60 : 3
            try? await Task.sleep(for: .seconds(waitSecs))
        }
    }

    private func refreshPingCache() async -> Bool {
        guard let provider = currentProvider,
              let base = try? ProbeFormat.normalizeBaseURL(settings.backendURL)
        else { return false }

        let uuids = snapshot.nodes.map(\.uuid)
        guard !uuids.isEmpty else { return false }

        let client = ProbeHTTPClient(
            customUserAgent: settings.customUserAgent,
            acceptInvalidCerts: settings.acceptInvalidCerts,
            timeoutSecs: 10
        )
        let credential = settings.credential
        let concurrency = max(1, provider.pingConcurrency)

        var fresh: [String: PingData] = [:]
        var idx = 0
        while idx < uuids.count, !Task.isCancelled {
            let end = min(idx + concurrency, uuids.count)
            let batch = Array(uuids[idx..<end])
            await withTaskGroup(of: (String, PingData?).self) { group in
                for uuid in batch {
                    group.addTask {
                        let data = await ProviderRouter.fetchPing(
                            provider: provider,
                            client: client,
                            base: base,
                            credential: credential,
                            uuid: uuid,
                            hours: 1
                        )
                        return (uuid, data)
                    }
                }
                for await (uuid, data) in group {
                    if let data, !data.points.isEmpty {
                        fresh[uuid] = data
                    }
                }
            }
            idx = end
        }

        if Task.isCancelled { return false }
        if fresh.isEmpty { return true }

        pingRecords = fresh
        for i in snapshot.nodes.indices {
            if let cached = fresh[snapshot.nodes[i].uuid], cached.summary != .empty {
                snapshot.nodes[i].latencyMs = cached.summary.latencyMs
                snapshot.nodes[i].lossShare = cached.summary.lossShare
            }
        }
        let update = EngineUpdate(snapshot: snapshot, history: history, pingRecords: pingRecords)
        await onUpdate(update)
        return true
    }
}
