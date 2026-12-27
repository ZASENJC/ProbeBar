import Foundation

public struct EngineUpdate: Sendable {
    public let snapshot: MonitorSnapshot
    public let history: NetHistoryBuffer
    /// Latest 1-hour ping/quality records per node UUID (for quality bar & badge summaries).
    public let pingRecords: [String: PingData]
    /// Range-specific backend historical telemetry keyed by `(uuid, range)` (for 5m/15m/1h/6h/12h charts).
    public let rangeHistory: [HistoryCacheKey: PingData]
}

/// Background monitoring engine coordinating live WS/HTTP sessions, automatic
/// reconnect backoff, in-memory telemetry history, and on-demand / periodic
/// backend historical data loading for 5m / 15m / 1h / 6h / 12h windows.
public actor MonitorEngine {
    private var settings: AppSettings
    private var currentProvider: ProviderKind?
    private var snapshot: MonitorSnapshot = .offline("正在连接后端…")
    private var history = NetHistoryBuffer()
    private var pingRecords: [String: PingData] = [:]
    private var rangeHistory: [HistoryCacheKey: PingData] = [:]
    private var rangeFetchedAt: [HistoryCacheKey: Date] = [:]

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
        let rangeChanged = clean.chartRange != settings.chartRange
        settings = clean
        if needsReconnect {
            restartLoops(clearHistory: targetChanged)
        } else if rangeChanged {
            let targetRange = clean.chartRange
            Task { [weak self] in
                await self?.fetchFleetHistory(range: targetRange, force: false)
            }
        }
    }

    public func reconnectNow() {
        restartLoops(clearHistory: false)
    }

    /// Fetch backend historical data for all nodes at `range` (e.g., when user
    /// clicks 5m / 15m / 1h / 6h / 12h on the overview chart).
    public func requestFleetHistory(range: ChartRange) {
        Task { [weak self] in
            await self?.fetchFleetHistory(range: range, force: false)
        }
    }

    /// Fetch backend historical data for one specific node at `range` (e.g.,
    /// when user clicks 5m / 15m / 1h / 6h / 12h inside an expanded VPS card).
    public func requestNodeHistory(uuid: String, range: ChartRange) {
        Task { [weak self] in
            await self?.fetchSingleNodeHistory(uuid: uuid, range: range, force: false)
        }
    }

    private func emitCurrent() async {
        let update = EngineUpdate(
            snapshot: snapshot,
            history: history,
            pingRecords: pingRecords,
            rangeHistory: rangeHistory
        )
        await onUpdate(update)
    }

    private func restartLoops(clearHistory: Bool) {
        sessionTask?.cancel()
        pingTask?.cancel()

        if clearHistory {
            history.clear()
            pingRecords.removeAll()
            rangeHistory.removeAll()
            rangeFetchedAt.removeAll()
            currentProvider = nil
            snapshot = .offline(settings.backendURL.isEmpty ? "未配置后端地址，请在设置中填写" : "正在连接后端…")
            let update = EngineUpdate(
                snapshot: snapshot,
                history: history,
                pingRecords: pingRecords,
                rangeHistory: rangeHistory
            )
            Task { await onUpdate(update) }
        }

        let capturedSettings = settings
        sessionTask = Task { [weak self] in
            await self?.runMonitorLoop(settings: capturedSettings)
        }
        pingTask = Task { [weak self] in
            await self?.runHistoryLoop()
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
        await emitCurrent()
    }

    private func emitError(_ message: String) async {
        snapshot = MonitorSnapshot(
            backendOK: false,
            error: message,
            provider: currentProvider,
            transport: .disconnected,
            siteTitle: snapshot.siteTitle,
            nodes: snapshot.nodes,
            lastUpdateMs: ProbeFormat.nowMs()
        )
        await emitCurrent()
    }

    private func runHistoryLoop() async {
        while !Task.isCancelled {
            let activeRange = settings.chartRange
            let didFetchOneHour = await fetchFleetHistory(range: .oneHour, force: true)
            if didFetchOneHour && activeRange != .oneHour {
                _ = await fetchFleetHistory(range: activeRange, force: false)
            }
            // Refresh any per-node custom ranges currently configured.
            if didFetchOneHour {
                for (uuid, nodeRange) in settings.nodeChartRanges where nodeRange != .oneHour && nodeRange != activeRange {
                    await fetchSingleNodeHistory(uuid: uuid, range: nodeRange, force: false)
                }
            }
            let waitSecs = didFetchOneHour ? 60 : 3
            try? await Task.sleep(for: .seconds(waitSecs))
        }
    }

    private static func cacheTTL(for range: ChartRange) -> TimeInterval {
        switch range {
        case .fiveMinutes, .fifteenMinutes: 45
        case .oneHour: 60
        case .sixHours, .twelveHours: 120
        }
    }

    @discardableResult
    private func fetchFleetHistory(range: ChartRange, force: Bool) async -> Bool {
        guard let provider = currentProvider,
              let base = try? ProbeFormat.normalizeBaseURL(settings.backendURL)
        else { return false }

        let uuids = snapshot.nodes.map(\.uuid)
        guard !uuids.isEmpty else { return false }

        let now = Date()
        let ttl = Self.cacheTTL(for: range)
        let toFetch: [String] = force
            ? uuids
            : uuids.filter { uuid in
                let key = HistoryCacheKey(uuid: uuid, range: range)
                guard let last = rangeFetchedAt[key] else { return true }
                return now.timeIntervalSince(last) >= ttl
            }
        if toFetch.isEmpty {
            return true
        }

        let client = ProbeHTTPClient(
            customUserAgent: settings.customUserAgent,
            acceptInvalidCerts: settings.acceptInvalidCerts,
            timeoutSecs: 10
        )
        let credential = settings.credential
        let concurrency = max(1, provider.pingConcurrency)

        var fresh: [String: PingData] = [:]
        var idx = 0
        while idx < toFetch.count, !Task.isCancelled {
            let end = min(idx + concurrency, toFetch.count)
            let batch = Array(toFetch[idx..<end])
            await withTaskGroup(of: (String, PingData?).self) { group in
                for uuid in batch {
                    group.addTask {
                        let data = await ProviderRouter.fetchHistory(
                            provider: provider,
                            client: client,
                            base: base,
                            credential: credential,
                            uuid: uuid,
                            range: range
                        )
                        return (uuid, data)
                    }
                }
                for await (uuid, data) in group {
                    if let data {
                        fresh[uuid] = data
                    }
                }
            }
            idx = end
        }

        if Task.isCancelled { return false }
        let fetchedAt = Date()
        var anyNonEmpty = false
        for (uuid, data) in fresh {
            let key = HistoryCacheKey(uuid: uuid, range: range)
            rangeHistory[key] = data
            rangeFetchedAt[key] = fetchedAt
            if range == .oneHour, !data.points.isEmpty {
                pingRecords[uuid] = data
                anyNonEmpty = true
            } else if !data.points.isEmpty || !data.ratePoints.isEmpty || !data.cpuPoints.isEmpty {
                anyNonEmpty = true
            }
        }

        if range == .oneHour {
            for i in snapshot.nodes.indices {
                if let cached = pingRecords[snapshot.nodes[i].uuid], cached.summary != .empty {
                    snapshot.nodes[i].latencyMs = cached.summary.latencyMs
                    snapshot.nodes[i].lossShare = cached.summary.lossShare
                }
            }
        }
        if anyNonEmpty {
            await emitCurrent()
        }
        return true
    }

    private func fetchSingleNodeHistory(uuid: String, range: ChartRange, force: Bool) async {
        guard let provider = currentProvider,
              let base = try? ProbeFormat.normalizeBaseURL(settings.backendURL)
        else { return }
        let key = HistoryCacheKey(uuid: uuid, range: range)
        if !force, let last = rangeFetchedAt[key], Date().timeIntervalSince(last) < Self.cacheTTL(for: range) {
            return
        }
        let client = ProbeHTTPClient(
            customUserAgent: settings.customUserAgent,
            acceptInvalidCerts: settings.acceptInvalidCerts,
            timeoutSecs: 10
        )
        guard let data = await ProviderRouter.fetchHistory(
            provider: provider,
            client: client,
            base: base,
            credential: settings.credential,
            uuid: uuid,
            range: range
        ) else { return }
        if Task.isCancelled { return }
        rangeHistory[key] = data
        rangeFetchedAt[key] = Date()
        if range == .oneHour, !data.points.isEmpty {
            pingRecords[uuid] = data
        }
        await emitCurrent()
    }
}
