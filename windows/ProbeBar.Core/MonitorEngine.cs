using System.Collections.Concurrent;
using ProbeBar.Core.Providers;

namespace ProbeBar.Core;

public sealed record EngineUpdate(
    MonitorSnapshot Snapshot,
    NetHistoryBuffer History,
    IReadOnlyDictionary<string, PingData> PingRecords,
    IReadOnlyDictionary<HistoryCacheKey, PingData> RangeHistory);

public sealed class MonitorEngine : IDisposable
{
    private readonly object _gate = new();
    private AppSettings _settings;
    private ProviderKind? _currentProvider;
    private MonitorSnapshot _snapshot = MonitorSnapshot.Offline("正在连接后端…");
    private readonly NetHistoryBuffer _history = new();
    private readonly ConcurrentDictionary<string, PingData> _pingRecords = new(StringComparer.Ordinal);
    private readonly ConcurrentDictionary<HistoryCacheKey, PingData> _rangeHistory = new();
    private readonly ConcurrentDictionary<HistoryCacheKey, DateTime> _rangeFetchedAt = new();

    private CancellationTokenSource? _loopCts;
    private readonly Action<EngineUpdate> _onUpdate;

    public MonitorEngine(AppSettings settings, Action<EngineUpdate> onUpdate)
    {
        _settings = settings.Sanitized();
        _onUpdate = onUpdate;
    }

    public void Start() => RestartLoops(clearHistory: false);

    public void Stop()
    {
        lock (_gate)
        {
            _loopCts?.Cancel();
            _loopCts?.Dispose();
            _loopCts = null;
        }
    }

    public void UpdateSettings(AppSettings newSettings)
    {
        var clean = newSettings.Sanitized();
        bool needsReconnect, targetChanged, rangeChanged;
        lock (_gate)
        {
            needsReconnect = clean.ConnectionDiffersFrom(_settings);
            targetChanged = clean.BackendUrl != _settings.BackendUrl
                            || clean.BackendKind != _settings.BackendKind
                            || clean.Credential != _settings.Credential
                            || clean.CustomUserAgent != _settings.CustomUserAgent;
            rangeChanged = clean.ChartRange != _settings.ChartRange;
            _settings = clean;
        }
        if (needsReconnect)
        {
            RestartLoops(clearHistory: targetChanged);
        }
        else if (rangeChanged)
        {
            RequestFleetHistory(clean.ChartRange);
        }
    }

    public void ReconnectNow() => RestartLoops(clearHistory: false);

    public void RequestFleetHistory(ChartRange range)
    {
        var ct = CurrentToken();
        if (ct is null) return;
        _ = Task.Run(() => FetchFleetHistoryAsync(range, force: false, ct.Value));
    }

    public void RequestNodeHistory(string uuid, ChartRange range)
    {
        var ct = CurrentToken();
        if (ct is null) return;
        _ = Task.Run(() => FetchSingleNodeHistoryAsync(uuid, range, force: false, ct.Value));
    }

    private CancellationToken? CurrentToken()
    {
        lock (_gate) return _loopCts?.Token;
    }

    private void EmitCurrent()
    {
        MonitorSnapshot snap;
        lock (_gate) snap = _snapshot;
        var update = new EngineUpdate(
            snap,
            _history,
            new Dictionary<string, PingData>(_pingRecords),
            new Dictionary<HistoryCacheKey, PingData>(_rangeHistory));
        _onUpdate(update);
    }

    private void RestartLoops(bool clearHistory)
    {
        CancellationToken token;
        AppSettings captured;
        lock (_gate)
        {
            _loopCts?.Cancel();
            _loopCts?.Dispose();
            _loopCts = new CancellationTokenSource();
            token = _loopCts.Token;
            captured = _settings.Clone();

            if (clearHistory)
            {
                _history.Clear();
                _pingRecords.Clear();
                _rangeHistory.Clear();
                _rangeFetchedAt.Clear();
                _currentProvider = null;
                _snapshot = MonitorSnapshot.Offline(string.IsNullOrEmpty(captured.BackendUrl)
                    ? "未配置后端地址，请在设置中填写"
                    : "正在连接后端…");
            }
        }
        if (clearHistory) EmitCurrent();

        _ = Task.Run(() => RunMonitorLoopAsync(captured, token));
        _ = Task.Run(() => RunHistoryLoopAsync(token));
    }

    private async Task RunMonitorLoopAsync(AppSettings settings, CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            if (string.IsNullOrEmpty(settings.BackendUrl))
            {
                EmitError("未配置后端地址，请在设置中填写");
                return;
            }

            using var client = new ProbeHttpClient(settings.CustomUserAgent, settings.AcceptInvalidCerts, timeoutSecs: 10);
            try
            {
                var baseUrl = ProbeFormat.NormalizeBaseUrl(settings.BackendUrl);
                var provider = await ProviderRouter.ResolveProviderAsync(client, settings, baseUrl, ct);
                lock (_gate) _currentProvider = provider;

                await ProviderRouter.RunSessionAsync(provider, client, baseUrl, settings, snap =>
                {
                    HandleSnapshot(snap);
                    return Task.CompletedTask;
                }, ct);
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                return;
            }
            catch (Exception ex)
            {
                if (ct.IsCancellationRequested) return;
                EmitError(ex.Message);
            }

            try { await Task.Delay(TimeSpan.FromSeconds(5), ct); }
            catch (OperationCanceledException) { return; }
        }
    }

    private void HandleSnapshot(MonitorSnapshot incoming)
    {
        var mergedNodes = new List<NodeSnapshot>(incoming.Nodes.Count);
        var frameNodes = new Dictionary<string, NodeFrameSample>(incoming.Nodes.Count, StringComparer.Ordinal);
        foreach (var n in incoming.Nodes)
        {
            var cur = n;
            if (_pingRecords.TryGetValue(n.Uuid, out var cached) && cached.Summary != PingSummary.Empty)
            {
                cur = cur with
                {
                    LatencyMs = cached.Summary.LatencyMs,
                    LossShare = cached.Summary.LossShare
                };
            }
            mergedNodes.Add(cur);
            frameNodes[cur.Uuid] = new NodeFrameSample(
                Up: cur.HasMetrics ? cur.NetUp : 0,
                Down: cur.HasMetrics ? cur.NetDown : 0,
                Cpu: cur.HasMetrics ? cur.CpuUsage : 0,
                LatencyMs: cur.LatencyMs,
                LossPct: cur.LossShare is { } ls ? ls * 100.0 : null,
                Online: cur.Online,
                HasMetrics: cur.HasMetrics);
        }

        var updated = incoming.WithNodes(mergedNodes);
        lock (_gate) _snapshot = updated;
        _history.Push(new NetFrame(updated.LastUpdateMs, frameNodes));
        EmitCurrent();
    }

    private void EmitError(string message)
    {
        lock (_gate)
        {
            _snapshot = new MonitorSnapshot(
                backendOk: false,
                error: message,
                provider: _currentProvider,
                transport: TransportMode.Disconnected,
                siteTitle: _snapshot.SiteTitle,
                nodes: _snapshot.Nodes,
                lastUpdateMs: ProbeFormat.NowMs());
        }
        EmitCurrent();
    }

    private async Task RunHistoryLoopAsync(CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            AppSettings cur;
            lock (_gate) cur = _settings.Clone();

            var didFetchOneHour = await FetchFleetHistoryAsync(ChartRange.OneHour, force: true, ct);
            if (didFetchOneHour && cur.ChartRange != ChartRange.OneHour)
                await FetchFleetHistoryAsync(cur.ChartRange, force: false, ct);

            if (didFetchOneHour)
            {
                foreach (var (uuid, nodeRange) in cur.NodeChartRanges)
                {
                    if (nodeRange != ChartRange.OneHour && nodeRange != cur.ChartRange)
                        await FetchSingleNodeHistoryAsync(uuid, nodeRange, force: false, ct);
                }
            }

            try { await Task.Delay(TimeSpan.FromSeconds(didFetchOneHour ? 60 : 3), ct); }
            catch (OperationCanceledException) { return; }
        }
    }

    private static double CacheTtlSecs(ChartRange range) => range switch
    {
        ChartRange.FiveMinutes or ChartRange.FifteenMinutes => 45,
        ChartRange.OneHour => 60,
        _ => 120
    };

    private async Task<bool> FetchFleetHistoryAsync(ChartRange range, bool force, CancellationToken ct)
    {
        ProviderKind? provider;
        AppSettings settings;
        List<string> uuids;
        lock (_gate)
        {
            provider = _currentProvider;
            settings = _settings.Clone();
            uuids = _snapshot.Nodes.Select(n => n.Uuid).ToList();
        }
        if (provider is null || uuids.Count == 0) return false;

        string baseUrl;
        try { baseUrl = ProbeFormat.NormalizeBaseUrl(settings.BackendUrl); }
        catch { return false; }

        var now = DateTime.UtcNow;
        var ttl = CacheTtlSecs(range);
        var toFetch = force
            ? uuids
            : uuids.Where(u => !_rangeFetchedAt.TryGetValue(new HistoryCacheKey(u, range), out var last)
                               || (now - last).TotalSeconds >= ttl).ToList();
        if (toFetch.Count == 0) return true;

        using var client = new ProbeHttpClient(settings.CustomUserAgent, settings.AcceptInvalidCerts, timeoutSecs: 10);
        int concurrency = Math.Max(1, provider.Value.PingConcurrency());
        using var sem = new SemaphoreSlim(concurrency, concurrency);
        var fresh = new ConcurrentDictionary<string, PingData>(StringComparer.Ordinal);

        var tasks = toFetch.Select(async uuid =>
        {
            await sem.WaitAsync(ct);
            try
            {
                var data = await ProviderRouter.FetchHistoryAsync(provider.Value, client, baseUrl, settings.Credential, uuid, range, ct);
                if (data is not null) fresh[uuid] = data;
            }
            catch { }
            finally { sem.Release(); }
        });

        try { await Task.WhenAll(tasks); }
        catch (OperationCanceledException) { return false; }

        if (ct.IsCancellationRequested) return false;
        var fetchedAt = DateTime.UtcNow;
        bool anyNonEmpty = false;
        foreach (var (uuid, data) in fresh)
        {
            var key = new HistoryCacheKey(uuid, range);
            _rangeHistory[key] = data;
            _rangeFetchedAt[key] = fetchedAt;
            if (range == ChartRange.OneHour && data.Points.Count > 0)
            {
                _pingRecords[uuid] = data;
                anyNonEmpty = true;
            }
            else if (data.Points.Count > 0 || data.RatePoints.Count > 0 || data.CpuPoints.Count > 0)
            {
                anyNonEmpty = true;
            }
        }

        if (range == ChartRange.OneHour)
        {
            lock (_gate)
            {
                var patched = _snapshot.Nodes.Select(n =>
                    _pingRecords.TryGetValue(n.Uuid, out var cached) && cached.Summary != PingSummary.Empty
                        ? n with { LatencyMs = cached.Summary.LatencyMs, LossShare = cached.Summary.LossShare }
                        : n).ToList();
                _snapshot = _snapshot.WithNodes(patched);
            }
        }

        if (anyNonEmpty) EmitCurrent();
        return true;
    }

    private async Task FetchSingleNodeHistoryAsync(string uuid, ChartRange range, bool force, CancellationToken ct)
    {
        ProviderKind? provider;
        AppSettings settings;
        lock (_gate)
        {
            provider = _currentProvider;
            settings = _settings.Clone();
        }
        if (provider is null) return;

        var key = new HistoryCacheKey(uuid, range);
        if (!force && _rangeFetchedAt.TryGetValue(key, out var last)
            && (DateTime.UtcNow - last).TotalSeconds < CacheTtlSecs(range))
            return;

        string baseUrl;
        try { baseUrl = ProbeFormat.NormalizeBaseUrl(settings.BackendUrl); }
        catch { return; }

        using var client = new ProbeHttpClient(settings.CustomUserAgent, settings.AcceptInvalidCerts, timeoutSecs: 10);
        var data = await ProviderRouter.FetchHistoryAsync(provider.Value, client, baseUrl, settings.Credential, uuid, range, ct);
        if (data is null || ct.IsCancellationRequested) return;

        _rangeHistory[key] = data;
        _rangeFetchedAt[key] = DateTime.UtcNow;
        if (range == ChartRange.OneHour && data.Points.Count > 0)
            _pingRecords[uuid] = data;
        EmitCurrent();
    }

    public void Dispose() => Stop();
}
