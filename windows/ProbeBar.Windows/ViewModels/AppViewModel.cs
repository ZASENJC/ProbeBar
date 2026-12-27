using System.Diagnostics;
using Microsoft.Win32;
using ProbeBar.Core;
using ProbeBar.Core.Providers;
using ProbeBar.Windows.Native;
using WpfApplication = System.Windows.Application;

namespace ProbeBar.Windows.ViewModels;

public enum NodeSortKey
{
    DefaultOrder,
    Name,
    Cpu,
    Mem,
    Net,
    Traffic,
    Latency,
    Loss,
    Expiry
}

public static class NodeSortKeyExtensions
{
    public static readonly NodeSortKey[] All =
    [
        NodeSortKey.DefaultOrder,
        NodeSortKey.Name,
        NodeSortKey.Cpu,
        NodeSortKey.Mem,
        NodeSortKey.Net,
        NodeSortKey.Traffic,
        NodeSortKey.Latency,
        NodeSortKey.Loss,
        NodeSortKey.Expiry
    ];

    public static string Label(this NodeSortKey key) => key switch
    {
        NodeSortKey.DefaultOrder => "默认排序",
        NodeSortKey.Name => "名称",
        NodeSortKey.Cpu => "CPU",
        NodeSortKey.Mem => "内存",
        NodeSortKey.Net => "实时网速",
        NodeSortKey.Traffic => "累计流量",
        NodeSortKey.Latency => "延迟",
        NodeSortKey.Loss => "丢包",
        NodeSortKey.Expiry => "到期时间",
        _ => "默认排序"
    };
}

public sealed class AppViewModel : IDisposable
{
    private const string RunRegistryPath = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string RunValueName = "ProbeBar";

    private readonly SettingsStore _store;
    private MonitorEngine? _engine;
    private CancellationTokenSource? _debounceSaveCts;

    public AppSettings Settings { get; private set; }
    public MonitorSnapshot Snapshot { get; private set; } = MonitorSnapshot.Offline("正在连接后端…");
    public NetHistoryBuffer History { get; private set; } = new();
    public IReadOnlyDictionary<string, PingData> PingRecords { get; private set; } = new Dictionary<string, PingData>();
    public IReadOnlyDictionary<HistoryCacheKey, PingData> RangeHistory { get; private set; } = new Dictionary<HistoryCacheKey, PingData>();

    public bool IsPinned { get; set; }
    public string SearchQuery { get; set; } = "";
    public string? SelectedGroup { get; set; }
    public HashSet<string> SelectedTags { get; } = new(StringComparer.Ordinal);
    public NodeSortKey SortKey { get; private set; } = NodeSortKey.DefaultOrder;
    public bool SortAscending { get; private set; } = true;
    public HashSet<string> ExpandedNodeIds { get; } = new(StringComparer.Ordinal);

    public List<NodeOption> NodePickerOptions { get; private set; } = [];
    public string NodePickerStatus { get; private set; } = "";

    public event Action? StateChanged;
    public event Action? OpenSettingsRequested;
    public event Action? ResetFlyoutHeightRequested;

    public AppViewModel(SettingsStore? store = null)
    {
        _store = store ?? new SettingsStore();
        Settings = _store.Load();
    }

    public void Start()
    {
        ThemeManager.Apply(Settings.Theme);
        _engine = new MonitorEngine(Settings, update =>
        {
            WpfApplication.Current?.Dispatcher.BeginInvoke(() => ApplyEngineUpdate(update));
        });
        _engine.Start();
        NotifyChanged();
    }

    public void Stop() => _engine?.Stop();

    private void ApplyEngineUpdate(EngineUpdate update)
    {
        Snapshot = update.Snapshot;
        History = update.History;
        PingRecords = update.PingRecords;
        RangeHistory = update.RangeHistory;

        if (NodePickerOptions.Count == 0 && Snapshot.Nodes.Count > 0)
        {
            NodePickerOptions = Snapshot.Nodes
                .Select(n => new NodeOption(n.Uuid, n.Name, n.Tags))
                .ToList();
        }
        if (SelectedGroup is not null && !AvailableGroups.Contains(SelectedGroup))
            SelectedGroup = null;
        SelectedTags.IntersectWith(AvailableTags);
        NotifyChanged();
    }

    public void NotifyChanged() => StateChanged?.Invoke();

    public void ScheduleSaveSettings()
    {
        _debounceSaveCts?.Cancel();
        _debounceSaveCts?.Dispose();
        var cts = new CancellationTokenSource();
        _debounceSaveCts = cts;
        _ = Task.Run(async () =>
        {
            try
            {
                await Task.Delay(250, cts.Token);
                WpfApplication.Current?.Dispatcher.BeginInvoke(CommitSettingsNow);
            }
            catch (OperationCanceledException) { }
        });
    }

    public void CommitSettingsNow()
    {
        _debounceSaveCts?.Cancel();
        Settings = Settings.Sanitized();
        try { _store.Save(Settings); } catch { }
        ThemeManager.Apply(Settings.Theme);
        _engine?.UpdateSettings(Settings);
        NotifyChanged();
    }

    public void ReconnectNow() => _engine?.ReconnectNow();

    public void RequestOpenSettings() => OpenSettingsRequested?.Invoke();

    public void ToggleNodeExpanded(string uuid)
    {
        if (!ExpandedNodeIds.Remove(uuid))
        {
            ExpandedNodeIds.Add(uuid);
            _engine?.RequestNodeHistory(uuid, GetNodeChartRange(uuid));
        }
        NotifyChanged();
    }

    public void SetNodeVisible(string uuid, bool visible)
    {
        var set = new HashSet<string>(Settings.HiddenNodes, StringComparer.Ordinal);
        if (visible) set.Remove(uuid);
        else set.Add(uuid);
        Settings.HiddenNodes = set.OrderBy(x => x, StringComparer.Ordinal).ToList();
        CommitSettingsNow();
    }

    public void ShowAllNodes()
    {
        Settings.HiddenNodes = [];
        CommitSettingsNow();
    }

    public void HideAllListedNodes()
    {
        Settings.HiddenNodes = NodePickerOptions.Select(o => o.Uuid).ToList();
        CommitSettingsNow();
    }

    public void SetChartRange(ChartRange range)
    {
        Settings.ChartRange = range;
        CommitSettingsNow();
        _engine?.RequestFleetHistory(range);
    }

    public void SavePopoverHeight(double height)
    {
        var clamped = Math.Round(PopoverHeightBounds.Clamp(height));
        if (Math.Abs(Settings.PopoverHeight - clamped) < 0.5) return;
        Settings.PopoverHeight = clamped;
        try { _store.Save(Settings.Sanitized()); } catch { }
        NotifyChanged();
    }

    public void ResetPopoverHeight()
    {
        SavePopoverHeight(PopoverHeightBounds.DefaultHeight);
        ResetFlyoutHeightRequested?.Invoke();
    }

    public void SetAggregateChartMetric(ChartMetric metric)
    {
        if (Settings.AggregateChartMetric == metric) return;
        Settings.AggregateChartMetric = metric;
        try { _store.Save(Settings.Sanitized()); } catch { }
        NotifyChanged();
    }

    public ChartMetric GetNodeChartMetric(string uuid) =>
        Settings.NodeChartMetrics.TryGetValue(uuid, out var m) ? m : ChartMetric.Rate;

    public void SetNodeChartMetric(string uuid, ChartMetric metric)
    {
        if (metric == ChartMetric.Rate) Settings.NodeChartMetrics.Remove(uuid);
        else Settings.NodeChartMetrics[uuid] = metric;
        try { _store.Save(Settings.Sanitized()); } catch { }
        NotifyChanged();
    }

    public ChartRange GetNodeChartRange(string uuid) =>
        Settings.NodeChartRanges.TryGetValue(uuid, out var r) ? r : Settings.ChartRange;

    public void SetNodeChartRange(string uuid, ChartRange range)
    {
        Settings.NodeChartRanges[uuid] = range;
        try { _store.Save(Settings.Sanitized()); } catch { }
        _engine?.RequestNodeHistory(uuid, range);
        NotifyChanged();
    }

    public void SetSort(NodeSortKey key)
    {
        if (SortKey == key)
        {
            SortAscending = !SortAscending;
        }
        else
        {
            SortKey = key;
            SortAscending = key is NodeSortKey.DefaultOrder or NodeSortKey.Name or NodeSortKey.Latency or NodeSortKey.Expiry;
        }
        NotifyChanged();
    }

    public void ClearFilters()
    {
        SearchQuery = "";
        SelectedGroup = null;
        SelectedTags.Clear();
        NotifyChanged();
    }

    public async Task<(bool Ok, string Message)> TestConnectionAsync()
    {
        var current = Settings.Sanitized();
        try
        {
            var result = await ProviderRouter.TestConnectionAsync(current);
            NodePickerOptions = result.Nodes;
            NodePickerStatus = $"共 {result.Nodes.Count} 个节点";
            NotifyChanged();
            return (true, result.SummaryMessage);
        }
        catch (Exception ex)
        {
            return (false, ex.Message);
        }
    }

    public async Task RefreshNodeOptionsAsync()
    {
        var current = Settings.Sanitized();
        NodePickerStatus = "正在获取…";
        NotifyChanged();
        try
        {
            var result = await ProviderRouter.TestConnectionAsync(current);
            NodePickerOptions = result.Nodes;
            NodePickerStatus = $"共 {result.Nodes.Count} 个节点";
            _engine?.ReconnectNow();
        }
        catch (Exception ex)
        {
            NodePickerStatus = ex.Message;
        }
        NotifyChanged();
    }

    public void OpenWebDashboard()
    {
        try
        {
            var baseUrl = ProbeFormat.NormalizeBaseUrl(Settings.BackendUrl);
            Process.Start(new ProcessStartInfo(baseUrl) { UseShellExecute = true });
        }
        catch
        {
            OpenSettingsRequested?.Invoke();
        }
    }

    public bool GetLaunchAtStartup()
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(RunRegistryPath, writable: false);
            return key?.GetValue(RunValueName) is string s && !string.IsNullOrWhiteSpace(s);
        }
        catch
        {
            return false;
        }
    }

    public void SetLaunchAtStartup(bool enabled)
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(RunRegistryPath, writable: true);
            if (key is null) return;
            if (enabled)
            {
                var exe = Environment.ProcessPath;
                if (!string.IsNullOrWhiteSpace(exe))
                    key.SetValue(RunValueName, $"\"{exe}\"");
            }
            else
            {
                key.DeleteValue(RunValueName, throwOnMissingValue: false);
            }
        }
        catch { }
    }

    // MARK: - Computed View Data

    public FleetAggregate Aggregate => FleetAggregate.Compute(Snapshot.Nodes);
    public TrayIconState TrayState => TrayIconState.Evaluate(Settings, Snapshot);

    public string TrayTooltip
    {
        get
        {
            if (!Snapshot.BackendOk)
                return "ProbeBar · 未连接";
            var agg = Aggregate;
            var title = string.IsNullOrWhiteSpace(Snapshot.SiteTitle) ? "ProbeBar" : Snapshot.SiteTitle;
            return $"{title} ({agg.Online}/{agg.Total})\n↑{ProbeFormat.CompactRate(agg.NetUp)}  ↓{ProbeFormat.CompactRate(agg.NetDown)}";
        }
    }

    public List<NodeSnapshot> UnhiddenNodes
    {
        get
        {
            var hidden = new HashSet<string>(Settings.HiddenNodes, StringComparer.Ordinal);
            return Snapshot.Nodes.Where(n => !hidden.Contains(n.Uuid)).ToList();
        }
    }

    public List<string> AvailableGroups
    {
        get
        {
            var unhidden = UnhiddenNodes;
            var groups = unhidden.Select(n => n.Group).Where(g => !string.IsNullOrEmpty(g))
                .Distinct(StringComparer.Ordinal)
                .OrderBy(ProbeFormat.GroupDisplayName, StringComparer.CurrentCultureIgnoreCase)
                .ToList();
            if (groups.Count > 0 && unhidden.Any(n => string.IsNullOrEmpty(n.Group)))
                groups.Add("");
            return groups;
        }
    }

    public List<string> AvailableTags =>
        UnhiddenNodes.SelectMany(n => n.Tags)
            .Distinct(StringComparer.Ordinal)
            .OrderBy(t => t, StringComparer.CurrentCultureIgnoreCase)
            .ToList();

    public NodeBadge EffectiveBadge =>
        Settings.NodeBadge == NodeBadge.Tags && UnhiddenNodes.Count > 0 && AvailableTags.Count == 0
            ? NodeBadge.Net
            : Settings.NodeBadge;

    public bool HasActiveFilters =>
        !string.IsNullOrWhiteSpace(SearchQuery) || SelectedGroup is not null || SelectedTags.Count > 0;

    public List<NodeSnapshot> VisibleNodes
    {
        get
        {
            var q = (SearchQuery ?? "").Trim();
            var filtered = UnhiddenNodes.Where(n =>
            {
                if (SelectedGroup is not null && n.Group != SelectedGroup) return false;
                if (SelectedTags.Count > 0 && !n.Tags.Any(t => SelectedTags.Contains(t))) return false;
                if (q.Length > 0)
                {
                    bool hit = n.Name.Contains(q, StringComparison.OrdinalIgnoreCase)
                               || n.Region.Contains(q, StringComparison.OrdinalIgnoreCase)
                               || n.Group.Contains(q, StringComparison.OrdinalIgnoreCase)
                               || ProbeFormat.GroupDisplayName(n.Group).Contains(q, StringComparison.OrdinalIgnoreCase)
                               || n.Tags.Any(t => t.Contains(q, StringComparison.OrdinalIgnoreCase));
                    if (!hit) return false;
                }
                return true;
            }).ToList();

            filtered.Sort(CompareNodes);
            return filtered;
        }
    }

    private int CompareNodes(NodeSnapshot a, NodeSnapshot b) => SortKey switch
    {
        NodeSortKey.DefaultOrder => a.SortOrder != b.SortOrder
            ? (SortAscending ? a.SortOrder.CompareTo(b.SortOrder) : b.SortOrder.CompareTo(a.SortOrder))
            : CompareName(a, b, SortAscending),
        NodeSortKey.Name => CompareName(a, b, SortAscending),
        NodeSortKey.Cpu => CompareOptional(a.Online && a.HasMetrics ? a.CpuUsage : null, b.Online && b.HasMetrics ? b.CpuUsage : null, a, b),
        NodeSortKey.Mem => CompareOptional(a.Online && a.HasMetrics ? a.MemPct : null, b.Online && b.HasMetrics ? b.MemPct : null, a, b),
        NodeSortKey.Net => CompareOptional(a.Online && a.HasMetrics ? a.NetUp + a.NetDown : null, b.Online && b.HasMetrics ? b.NetUp + b.NetDown : null, a, b),
        NodeSortKey.Traffic => CompareOptional((double)(a.TotalUp + a.TotalDown), (double)(b.TotalUp + b.TotalDown), a, b),
        NodeSortKey.Latency => CompareOptional(a.LatencyMs, b.LatencyMs, a, b),
        NodeSortKey.Loss => CompareOptional(a.LossShare, b.LossShare, a, b),
        NodeSortKey.Expiry => CompareOptional(ProbeFormat.RemainingDays(a.ExpiredAt), ProbeFormat.RemainingDays(b.ExpiredAt), a, b),
        _ => 0
    };

    private static int CompareName(NodeSnapshot a, NodeSnapshot b, bool asc)
    {
        int cmp = StringComparer.CurrentCultureIgnoreCase.Compare(a.Name, b.Name);
        return asc ? cmp : -cmp;
    }

    private int CompareOptional(double? va, double? vb, NodeSnapshot a, NodeSnapshot b)
    {
        if (va is null && vb is null) return CompareName(a, b, true);
        if (va is null) return 1;
        if (vb is null) return -1;
        int cmp = va.Value.CompareTo(vb.Value);
        if (cmp == 0) return CompareName(a, b, true);
        return SortAscending ? cmp : -cmp;
    }

    private Dictionary<string, PingData> HistoryMapFor(ChartRange range)
    {
        var map = new Dictionary<string, PingData>(StringComparer.Ordinal);
        foreach (var node in Snapshot.Nodes)
        {
            if (RangeHistory.TryGetValue(new HistoryCacheKey(node.Uuid, range), out var exact))
                map[node.Uuid] = exact;
            else if ((int)range <= (int)ChartRange.OneHour && PingRecords.TryGetValue(node.Uuid, out var oneH))
                map[node.Uuid] = oneH;
        }
        return map;
    }

    private PingData? NodeHistoryFor(string uuid, ChartRange range)
    {
        if (RangeHistory.TryGetValue(new HistoryCacheKey(uuid, range), out var exact)) return exact;
        if ((int)range <= (int)ChartRange.OneHour && PingRecords.TryGetValue(uuid, out var oneH)) return oneH;
        return null;
    }

    public List<NetPoint> AggregateChartSeries =>
        History.AggregateSeries((int)Settings.ChartRange, HistoryMapFor(Settings.ChartRange));

    public List<ScalarPoint> AggregateScalarSeries
    {
        get
        {
            var range = Settings.ChartRange;
            var map = HistoryMapFor(range);
            return Settings.AggregateChartMetric switch
            {
                ChartMetric.Cpu => History.AggregateCpuSeries((int)range, map),
                ChartMetric.Latency => History.AggregateLatencySeries((int)range, map),
                ChartMetric.Loss => History.AggregateLossSeries((int)range, map),
                _ => []
            };
        }
    }

    public List<NetPoint> NodeChartSeries(string uuid, ChartRange range) =>
        History.NodeSeries(uuid, (int)range, NodeHistoryFor(uuid, range));

    public List<ScalarPoint> NodeScalarSeries(string uuid, ChartMetric metric, ChartRange range)
    {
        var hist = NodeHistoryFor(uuid, range);
        return metric switch
        {
            ChartMetric.Cpu => History.NodeCpuSeries(uuid, (int)range, hist),
            ChartMetric.Latency => History.NodeLatencySeries(uuid, (int)range, hist),
            ChartMetric.Loss => History.NodeLossSeries(uuid, (int)range, hist),
            _ => []
        };
    }

    public double SharedChartMaxRate
    {
        get
        {
            double peak = 1024;
            foreach (var p in AggregateChartSeries)
                peak = Math.Max(peak, Math.Max(p.Up, p.Down));
            return peak * 1.15;
        }
    }

    public static double NodeMaxRate(IReadOnlyList<NetPoint> points)
    {
        double peak = 1024;
        foreach (var p in points)
            peak = Math.Max(peak, Math.Max(p.Up, p.Down));
        return peak * 1.15;
    }

    public void Dispose()
    {
        _debounceSaveCts?.Cancel();
        _debounceSaveCts?.Dispose();
        _engine?.Dispose();
    }
}
