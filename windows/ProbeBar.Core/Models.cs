using System.Globalization;
using System.Text.Json.Serialization;

namespace ProbeBar.Core;

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum BackendKind
{
    Auto,
    Cfsm,
    Komari,
    Monitor
}

public static class BackendKindExtensions
{
    public static string DisplayName(this BackendKind kind) => kind switch
    {
        BackendKind.Auto => "自动检测",
        BackendKind.Cfsm => "CF-Server-Monitor",
        BackendKind.Komari => "Komari",
        BackendKind.Monitor => "极简探针",
        _ => kind.ToString()
    };
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum ProviderKind
{
    Cfsm,
    Komari,
    Monitor
}

public static class ProviderKindExtensions
{
    public static string Label(this ProviderKind kind) => kind switch
    {
        ProviderKind.Cfsm => "CF-Server-Monitor",
        ProviderKind.Komari => "Komari",
        ProviderKind.Monitor => "极简探针",
        _ => kind.ToString()
    };

    public static int PingConcurrency(this ProviderKind kind) => kind switch
    {
        ProviderKind.Cfsm => 4,
        ProviderKind.Komari => 8,
        ProviderKind.Monitor => 1,
        _ => 4
    };
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum ThemeMode
{
    System,
    Light,
    Dark
}

public static class ThemeModeExtensions
{
    public static string DisplayName(this ThemeMode mode) => mode switch
    {
        ThemeMode.System => "跟随系统",
        ThemeMode.Light => "浅色",
        ThemeMode.Dark => "深色",
        _ => mode.ToString()
    };
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum NodeBadge
{
    Tags,
    Ping,
    Net,
    Expiry
}

public static class NodeBadgeExtensions
{
    public static string DisplayName(this NodeBadge badge) => badge switch
    {
        NodeBadge.Tags => "标签",
        NodeBadge.Ping => "延迟与丢包",
        NodeBadge.Net => "网络速率",
        NodeBadge.Expiry => "到期时间",
        _ => badge.ToString()
    };
}

public enum ChartRange
{
    FiveMinutes = 300,
    FifteenMinutes = 900,
    OneHour = 3600,
    SixHours = 21600,
    TwelveHours = 43200
}

public static class ChartRangeExtensions
{
    public static readonly ChartRange[] All =
    [
        ChartRange.FiveMinutes,
        ChartRange.FifteenMinutes,
        ChartRange.OneHour,
        ChartRange.SixHours,
        ChartRange.TwelveHours
    ];

    public static string ShortLabel(this ChartRange range) => range switch
    {
        ChartRange.FiveMinutes => "5m",
        ChartRange.FifteenMinutes => "15m",
        ChartRange.OneHour => "1h",
        ChartRange.SixHours => "6h",
        ChartRange.TwelveHours => "12h",
        _ => "15m"
    };

    public static string DisplayName(this ChartRange range) => range switch
    {
        ChartRange.FiveMinutes => "5 分钟",
        ChartRange.FifteenMinutes => "15 分钟",
        ChartRange.OneHour => "1 小时",
        ChartRange.SixHours => "6 小时",
        ChartRange.TwelveHours => "12 小时",
        _ => "15 分钟"
    };

    public static string CfsmHoursParam(this ChartRange range) => range switch
    {
        ChartRange.FiveMinutes => "0.167",
        ChartRange.FifteenMinutes => "0.5",
        ChartRange.OneHour => "1",
        ChartRange.SixHours => "6",
        ChartRange.TwelveHours => "12",
        _ => "1"
    };

    public static int WholeHours(this ChartRange range) => range switch
    {
        ChartRange.FiveMinutes or ChartRange.FifteenMinutes or ChartRange.OneHour => 1,
        ChartRange.SixHours => 6,
        ChartRange.TwelveHours => 12,
        _ => 1
    };
}

[JsonConverter(typeof(JsonStringEnumConverter))]
public enum ChartMetric
{
    Rate,
    Latency,
    Loss,
    Cpu
}

public static class ChartMetricExtensions
{
    public static string Label(this ChartMetric metric) => metric switch
    {
        ChartMetric.Rate => "速率",
        ChartMetric.Latency => "延迟",
        ChartMetric.Loss => "丢包",
        ChartMetric.Cpu => "CPU",
        _ => "速率"
    };

    public static string FullLabel(this ChartMetric metric) => metric switch
    {
        ChartMetric.Rate => "网络速率",
        ChartMetric.Latency => "网络延迟",
        ChartMetric.Loss => "丢包率",
        ChartMetric.Cpu => "CPU 占用",
        _ => "网络速率"
    };
}

public static class PopoverHeightBounds
{
    public const double MinHeight = 360;
    public const double DefaultHeight = 560;
    public const double HardMaxHeight = 1100;
    public const double ScreenMargin = 48;

    public static double Clamp(double proposed, double? availableScreenHeight = null)
    {
        var baseVal = double.IsFinite(proposed) ? proposed : DefaultHeight;
        double upper;
        if (availableScreenHeight is { } avail && double.IsFinite(avail))
        {
            var screenCap = Math.Max(MinHeight, avail - ScreenMargin);
            upper = Math.Min(HardMaxHeight, screenCap);
        }
        else
        {
            upper = HardMaxHeight;
        }
        return Math.Clamp(baseVal, MinHeight, Math.Max(MinHeight, upper));
    }
}

public sealed class AppSettings
{
    public string BackendUrl { get; set; } = "";
    public BackendKind BackendKind { get; set; } = BackendKind.Auto;
    public string Credential { get; set; } = "";
    public string CustomUserAgent { get; set; } = "";
    public int PollIntervalSecs { get; set; } = 3;
    public double CpuWarnPct { get; set; } = 80;
    public double MemWarnPct { get; set; } = 85;
    public bool AcceptInvalidCerts { get; set; } = false;
    public ChartRange ChartRange { get; set; } = ChartRange.FifteenMinutes;
    public ThemeMode Theme { get; set; } = ThemeMode.System;
    public List<string> HiddenNodes { get; set; } = [];
    public NodeBadge NodeBadge { get; set; } = NodeBadge.Tags;
    public bool KeepPopoverOpen { get; set; } = false;
    public double PopoverHeight { get; set; } = PopoverHeightBounds.DefaultHeight;
    public ChartMetric AggregateChartMetric { get; set; } = ChartMetric.Rate;
    public Dictionary<string, ChartMetric> NodeChartMetrics { get; set; } = new();
    public Dictionary<string, ChartRange> NodeChartRanges { get; set; } = new();

    public AppSettings Clone() => new()
    {
        BackendUrl = BackendUrl,
        BackendKind = BackendKind,
        Credential = Credential,
        CustomUserAgent = CustomUserAgent,
        PollIntervalSecs = PollIntervalSecs,
        CpuWarnPct = CpuWarnPct,
        MemWarnPct = MemWarnPct,
        AcceptInvalidCerts = AcceptInvalidCerts,
        ChartRange = ChartRange,
        Theme = Theme,
        HiddenNodes = [.. HiddenNodes],
        NodeBadge = NodeBadge,
        KeepPopoverOpen = KeepPopoverOpen,
        PopoverHeight = PopoverHeight,
        AggregateChartMetric = AggregateChartMetric,
        NodeChartMetrics = new Dictionary<string, ChartMetric>(NodeChartMetrics),
        NodeChartRanges = new Dictionary<string, ChartRange>(NodeChartRanges)
    };

    public AppSettings Sanitized()
    {
        var copy = Clone();
        copy.BackendUrl = (copy.BackendUrl ?? "").Trim().TrimEnd('/');
        copy.Credential = (copy.Credential ?? "").Trim();
        copy.CustomUserAgent = (copy.CustomUserAgent ?? "").Trim();
        copy.PollIntervalSecs = Math.Clamp(copy.PollIntervalSecs, 1, 60);
        copy.CpuWarnPct = Math.Clamp(double.IsFinite(copy.CpuWarnPct) ? copy.CpuWarnPct : 80, 1, 100);
        copy.MemWarnPct = Math.Clamp(double.IsFinite(copy.MemWarnPct) ? copy.MemWarnPct : 85, 1, 100);
        copy.PopoverHeight = Math.Round(PopoverHeightBounds.Clamp(copy.PopoverHeight));
        if (!Enum.IsDefined(copy.ChartRange))
            copy.ChartRange = ChartRange.FifteenMinutes;

        var seen = new HashSet<string>(StringComparer.Ordinal);
        copy.HiddenNodes = (copy.HiddenNodes ?? [])
            .Select(x => (x ?? "").Trim())
            .Where(x => x.Length > 0 && seen.Add(x))
            .ToList();
        copy.NodeChartMetrics ??= new Dictionary<string, ChartMetric>();
        copy.NodeChartRanges ??= new Dictionary<string, ChartRange>();
        return copy;
    }

    public bool ConnectionDiffersFrom(AppSettings other) =>
        BackendUrl != other.BackendUrl
        || BackendKind != other.BackendKind
        || Credential != other.Credential
        || CustomUserAgent != other.CustomUserAgent
        || AcceptInvalidCerts != other.AcceptInvalidCerts
        || PollIntervalSecs != other.PollIntervalSecs;
}

public sealed record ProbeReading(string Id, string Label, double? LatencyMs, double? LossPct);

public readonly record struct PingPoint(ulong TimestampMs, double LatencyMs, ulong TaskId, double? LossShare = null);

public readonly record struct PingSummary(double? LatencyMs, double? LossShare)
{
    public static readonly PingSummary Empty = new(null, null);
}

public sealed class PingData
{
    public static readonly PingData Empty = new([], PingSummary.Empty, [], []);

    public IReadOnlyList<PingPoint> Points { get; }
    public PingSummary Summary { get; }
    public IReadOnlyList<NetPoint> RatePoints { get; }
    public IReadOnlyList<ScalarPoint> CpuPoints { get; }

    public PingData(
        IReadOnlyList<PingPoint> points,
        PingSummary summary,
        IReadOnlyList<NetPoint>? ratePoints = null,
        IReadOnlyList<ScalarPoint>? cpuPoints = null)
    {
        Points = points;
        Summary = summary;
        RatePoints = ratePoints ?? [];
        CpuPoints = cpuPoints ?? [];
    }
}

public readonly record struct HistoryCacheKey(string Uuid, ChartRange Range);

public static class PingSummarizer
{
    public static PingSummary Summarize(IReadOnlyList<PingPoint> points)
    {
        if (points.Count == 0) return PingSummary.Empty;

        var latestByTask = new Dictionary<ulong, PingPoint>();
        foreach (var p in points)
        {
            if (!latestByTask.TryGetValue(p.TaskId, out var existing) || p.TimestampMs >= existing.TimestampMs)
                latestByTask[p.TaskId] = p;
        }

        double latSum = 0;
        int latCount = 0;
        foreach (var p in latestByTask.Values)
        {
            if (double.IsFinite(p.LatencyMs) && p.LatencyMs >= 0)
            {
                latSum += p.LatencyMs;
                latCount++;
            }
        }
        double? latency = latCount > 0 ? latSum / latCount : null;

        double lossSum = 0;
        foreach (var p in points)
        {
            lossSum += p.LossShare ?? (p.LatencyMs < 0 ? 1.0 : 0.0);
        }
        double? loss = lossSum / points.Count;
        return new PingSummary(latency, loss);
    }
}

public enum TransportMode
{
    WebSocket,
    Http,
    Disconnected
}

public static class TransportModeExtensions
{
    public static string Label(this TransportMode mode) => mode switch
    {
        TransportMode.WebSocket => "WS 实时",
        TransportMode.Http => "HTTP 轮询",
        TransportMode.Disconnected => "未连接",
        _ => "未连接"
    };
}

public sealed record NodeSnapshot
{
    public required string Uuid { get; init; }
    public required string Name { get; init; }
    public bool Online { get; init; }
    public bool HasMetrics { get; init; } = true;
    public string Region { get; init; } = "";
    public string Os { get; init; } = "";
    public string Arch { get; init; } = "";
    public string Group { get; init; } = "";
    public IReadOnlyList<string> Tags { get; init; } = [];
    public int SortOrder { get; init; }
    public double? LatencyMs { get; init; }
    public double? LossShare { get; init; }
    public IReadOnlyList<ProbeReading> Probes { get; init; } = [];
    public double CpuUsage { get; init; }
    public ulong RamUsed { get; init; }
    public ulong RamTotal { get; init; }
    public ulong SwapUsed { get; init; }
    public ulong SwapTotal { get; init; }
    public ulong DiskUsed { get; init; }
    public ulong DiskTotal { get; init; }
    public double NetUp { get; init; }
    public double NetDown { get; init; }
    public ulong TotalUp { get; init; }
    public ulong TotalDown { get; init; }
    public ulong TrafficLimit { get; init; }
    public ulong TrafficUsed { get; init; }
    public string TrafficPeriod { get; init; } = "";
    public string? ExpiredAt { get; init; }
    public ulong Tcp { get; init; }
    public ulong Udp { get; init; }
    public ulong UptimeSecs { get; init; }
    public string LoadAvg { get; init; } = "";

    public double MemPct => RamTotal > 0 ? (double)RamUsed / RamTotal * 100.0 : 0;
    public double DiskPct => DiskTotal > 0 ? (double)DiskUsed / DiskTotal * 100.0 : 0;
    public double TrafficPct => TrafficLimit > 0 ? (double)TrafficUsed / TrafficLimit * 100.0 : 0;
}

public sealed class MonitorSnapshot
{
    public bool BackendOk { get; }
    public string? Error { get; }
    public ProviderKind? Provider { get; }
    public TransportMode Transport { get; }
    public string SiteTitle { get; }
    public IReadOnlyList<NodeSnapshot> Nodes { get; }
    public ulong LastUpdateMs { get; }

    public MonitorSnapshot(
        bool backendOk,
        string? error,
        ProviderKind? provider = null,
        TransportMode transport = TransportMode.Disconnected,
        string siteTitle = "",
        IReadOnlyList<NodeSnapshot>? nodes = null,
        ulong? lastUpdateMs = null)
    {
        BackendOk = backendOk;
        Error = error;
        Provider = provider;
        Transport = transport;
        SiteTitle = siteTitle ?? "";
        Nodes = nodes ?? [];
        LastUpdateMs = lastUpdateMs ?? ProbeFormat.NowMs();
    }

    public static MonitorSnapshot Offline(string message) =>
        new(false, message, null, TransportMode.Disconnected, "", [], ProbeFormat.NowMs());

    public MonitorSnapshot WithNodes(IReadOnlyList<NodeSnapshot> nodes) =>
        new(BackendOk, Error, Provider, Transport, SiteTitle, nodes, LastUpdateMs);
}

public readonly record struct FleetAggregate(
    int Online,
    int Total,
    double Cpu,
    double MemPct,
    ulong RamUsed,
    ulong RamTotal,
    double NetUp,
    double NetDown,
    ulong TotalUp,
    ulong TotalDown,
    double? AvgLatencyMs,
    double? AvgLossPct)
{
    public static readonly FleetAggregate Empty = new(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, null, null);

    public static FleetAggregate Compute(IReadOnlyList<NodeSnapshot> nodes)
    {
        var onlineNodes = nodes.Where(n => n.Online).ToList();
        var reporting = onlineNodes.Where(n => n.HasMetrics).ToList();
        double denom = Math.Max(reporting.Count, 1);

        ulong ramUsed = 0, ramTotal = 0, totalUp = 0, totalDown = 0;
        double cpuSum = 0, netUp = 0, netDown = 0;
        foreach (var n in reporting)
        {
            ramUsed += n.RamUsed;
            ramTotal += n.RamTotal;
            totalUp += n.TotalUp;
            totalDown += n.TotalDown;
            cpuSum += n.CpuUsage;
            netUp += n.NetUp;
            netDown += n.NetDown;
        }
        double memPct = ramTotal > 0 ? (double)ramUsed / ramTotal * 100.0 : 0;

        var lats = onlineNodes
            .Where(n => n.LatencyMs is { } v && double.IsFinite(v) && v >= 0)
            .Select(n => n.LatencyMs!.Value)
            .ToList();
        var losses = onlineNodes
            .Where(n => n.LossShare is { } v && double.IsFinite(v) && v >= 0)
            .Select(n => n.LossShare!.Value)
            .ToList();

        return new FleetAggregate(
            Online: onlineNodes.Count,
            Total: nodes.Count,
            Cpu: cpuSum / denom,
            MemPct: memPct,
            RamUsed: ramUsed,
            RamTotal: ramTotal,
            NetUp: netUp,
            NetDown: netDown,
            TotalUp: totalUp,
            TotalDown: totalDown,
            AvgLatencyMs: lats.Count > 0 ? lats.Average() : null,
            AvgLossPct: losses.Count > 0 ? losses.Average() * 100.0 : null);
    }
}

public enum StatusSeverity
{
    Ok = 0,
    Warn = 1,
    Err = 2,
    Down = 3
}

public readonly record struct TrayIconState(StatusSeverity Severity, bool HasOfflineBadge)
{
    public static TrayIconState Evaluate(AppSettings settings, MonitorSnapshot snapshot)
    {
        if (!snapshot.BackendOk || snapshot.Nodes.Count == 0)
            return new TrayIconState(StatusSeverity.Down, false);

        var online = snapshot.Nodes.Where(n => n.Online).ToList();
        int offlineCount = snapshot.Nodes.Count - online.Count;
        if (online.Count == 0)
            return new TrayIconState(StatusSeverity.Err, false);

        var severity = StatusSeverity.Ok;
        double cpuErr = Math.Min(settings.CpuWarnPct + 15.0, 100.0);
        double memErr = Math.Min(settings.MemWarnPct + 15.0, 100.0);
        foreach (var n in online)
        {
            if (!n.HasMetrics) continue;
            var cpuS = n.CpuUsage >= cpuErr ? StatusSeverity.Err : (n.CpuUsage >= settings.CpuWarnPct ? StatusSeverity.Warn : StatusSeverity.Ok);
            var memS = n.MemPct >= memErr ? StatusSeverity.Err : (n.MemPct >= settings.MemWarnPct ? StatusSeverity.Warn : StatusSeverity.Ok);
            if (cpuS > severity) severity = cpuS;
            if (memS > severity) severity = memS;
        }
        return new TrayIconState(severity, offlineCount > 0);
    }
}

public readonly record struct NetPoint(ulong TimestampMs, double Up, double Down, bool Online = true);
public readonly record struct ScalarPoint(ulong TimestampMs, double Value);

public readonly record struct NodeFrameSample(
    double Up,
    double Down,
    double Cpu = 0,
    double? LatencyMs = null,
    double? LossPct = null,
    bool Online = true,
    bool HasMetrics = true);

public sealed record NetFrame(ulong TimestampMs, IReadOnlyDictionary<string, NodeFrameSample> Nodes);

public sealed class NetHistoryBuffer
{
    public const ulong RetentionMs = 12UL * 3600 * 1000;
    public const int MaxFrames = 30_000;
    private readonly List<NetFrame> _frames = [];
    private readonly object _gate = new();

    public void Push(NetFrame frame)
    {
        lock (_gate)
        {
            if (_frames.Count > 0 && frame.TimestampMs < _frames[^1].TimestampMs)
                return;
            _frames.Add(frame);
            var cutoff = frame.TimestampMs > RetentionMs ? frame.TimestampMs - RetentionMs : 0;
            int firstValid = _frames.FindIndex(f => f.TimestampMs >= cutoff);
            if (firstValid > 0)
                _frames.RemoveRange(0, firstValid);
            if (_frames.Count > MaxFrames)
                _frames.RemoveRange(0, _frames.Count - MaxFrames);
        }
    }

    public void Clear()
    {
        lock (_gate)
        {
            _frames.Clear();
        }
    }

    private List<NetFrame> SnapshotFrames()
    {
        lock (_gate)
        {
            return [.. _frames];
        }
    }

    private static ulong BucketWidthMs(int rangeSecs) => rangeSecs switch
    {
        <= 300 => 15_000,
        <= 900 => 30_000,
        <= 3600 => 60_000,
        <= 21_600 => 300_000,
        _ => 600_000
    };

    public List<NetPoint> AggregateSeries(
        int rangeSecs,
        IReadOnlyDictionary<string, PingData>? backendHistory = null,
        ulong? nowMs = null,
        int maxPoints = 180)
    {
        var now = nowMs ?? ProbeFormat.NowMs();
        var span = (ulong)Math.Max(0, rangeSecs) * 1000UL;
        var since = now > span ? now - span : 0;
        var bucketMs = BucketWidthMs(rangeSecs);

        var perBucketPerNode = new SortedDictionary<ulong, Dictionary<string, (double upSum, double downSum, int count)>>();
        if (backendHistory is not null)
        {
            foreach (var (uuid, data) in backendHistory)
            {
                foreach (var p in data.RatePoints)
                {
                    if (p.TimestampMs < since || p.TimestampMs > now) continue;
                    var key = (p.TimestampMs / bucketMs) * bucketMs;
                    if (!perBucketPerNode.TryGetValue(key, out var nodeMap))
                    {
                        nodeMap = new Dictionary<string, (double, double, int)>();
                        perBucketPerNode[key] = nodeMap;
                    }
                    nodeMap.TryGetValue(uuid, out var acc);
                    nodeMap[uuid] = (acc.upSum + p.Up, acc.downSum + p.Down, acc.count + 1);
                }
            }
        }

        var outList = new List<NetPoint>(perBucketPerNode.Count + 64);
        foreach (var (key, nodeMap) in perBucketPerNode)
        {
            double totalUp = 0, totalDown = 0;
            foreach (var acc in nodeMap.Values)
            {
                if (acc.count <= 0) continue;
                totalUp += acc.upSum / acc.count;
                totalDown += acc.downSum / acc.count;
            }
            outList.Add(new NetPoint(key, totalUp, totalDown, true));
        }

        var lastHistTs = outList.Count > 0 ? outList[^1].TimestampMs : 0UL;
        foreach (var frame in SnapshotFrames())
        {
            if (frame.TimestampMs < since || frame.TimestampMs <= lastHistTs) continue;
            double up = 0, down = 0;
            foreach (var entry in frame.Nodes.Values)
            {
                if (entry.Online && entry.HasMetrics)
                {
                    up += entry.Up;
                    down += entry.Down;
                }
            }
            outList.Add(new NetPoint(frame.TimestampMs, up, down, true));
        }
        return Downsample(outList, maxPoints);
    }

    public List<NetPoint> NodeSeries(
        string uuid,
        int rangeSecs,
        PingData? backendHistory = null,
        ulong? nowMs = null,
        int maxPoints = 180)
    {
        var now = nowMs ?? ProbeFormat.NowMs();
        var span = (ulong)Math.Max(0, rangeSecs) * 1000UL;
        var since = now > span ? now - span : 0;

        var outList = new List<NetPoint>();
        if (backendHistory is not null)
        {
            foreach (var p in backendHistory.RatePoints)
            {
                if (p.TimestampMs >= since && p.TimestampMs <= now)
                    outList.Add(p);
            }
        }
        var lastHistTs = outList.Count > 0 ? outList[^1].TimestampMs : 0UL;
        foreach (var frame in SnapshotFrames())
        {
            if (frame.TimestampMs < since || frame.TimestampMs <= lastHistTs) continue;
            if (!frame.Nodes.TryGetValue(uuid, out var entry)) continue;
            var active = entry.Online && entry.HasMetrics;
            outList.Add(new NetPoint(frame.TimestampMs, active ? entry.Up : 0, active ? entry.Down : 0, entry.Online));
        }
        return Downsample(outList, maxPoints);
    }

    public List<ScalarPoint> AggregateCpuSeries(
        int rangeSecs,
        IReadOnlyDictionary<string, PingData>? backendHistory = null,
        ulong? nowMs = null,
        int maxPoints = 180)
    {
        var now = nowMs ?? ProbeFormat.NowMs();
        var span = (ulong)Math.Max(0, rangeSecs) * 1000UL;
        var since = now > span ? now - span : 0;
        var bucketMs = BucketWidthMs(rangeSecs);

        var perBucketPerNode = new SortedDictionary<ulong, Dictionary<string, (double sum, int count)>>();
        if (backendHistory is not null)
        {
            foreach (var (uuid, data) in backendHistory)
            {
                foreach (var p in data.CpuPoints)
                {
                    if (p.TimestampMs < since || p.TimestampMs > now) continue;
                    var key = (p.TimestampMs / bucketMs) * bucketMs;
                    if (!perBucketPerNode.TryGetValue(key, out var nodeMap))
                    {
                        nodeMap = new Dictionary<string, (double, int)>();
                        perBucketPerNode[key] = nodeMap;
                    }
                    nodeMap.TryGetValue(uuid, out var acc);
                    nodeMap[uuid] = (acc.sum + p.Value, acc.count + 1);
                }
            }
        }

        var outList = new List<ScalarPoint>();
        foreach (var (key, nodeMap) in perBucketPerNode)
        {
            if (nodeMap.Count == 0) continue;
            double sum = 0;
            foreach (var acc in nodeMap.Values)
            {
                if (acc.count > 0) sum += acc.sum / acc.count;
            }
            outList.Add(new ScalarPoint(key, Math.Clamp(sum / nodeMap.Count, 0, 100)));
        }

        var lastHistTs = outList.Count > 0 ? outList[^1].TimestampMs : 0UL;
        foreach (var frame in SnapshotFrames())
        {
            if (frame.TimestampMs < since || frame.TimestampMs <= lastHistTs) continue;
            double sum = 0;
            int cnt = 0;
            foreach (var e in frame.Nodes.Values)
            {
                if (e.Online && e.HasMetrics)
                {
                    sum += e.Cpu;
                    cnt++;
                }
            }
            if (cnt > 0)
                outList.Add(new ScalarPoint(frame.TimestampMs, Math.Clamp(sum / cnt, 0, 100)));
        }
        return DownsampleScalar(outList, maxPoints);
    }

    public List<ScalarPoint> NodeCpuSeries(
        string uuid,
        int rangeSecs,
        PingData? backendHistory = null,
        ulong? nowMs = null,
        int maxPoints = 180)
    {
        var now = nowMs ?? ProbeFormat.NowMs();
        var span = (ulong)Math.Max(0, rangeSecs) * 1000UL;
        var since = now > span ? now - span : 0;

        var outList = new List<ScalarPoint>();
        if (backendHistory is not null)
        {
            foreach (var p in backendHistory.CpuPoints)
            {
                if (p.TimestampMs >= since && p.TimestampMs <= now)
                    outList.Add(p);
            }
        }
        var lastHistTs = outList.Count > 0 ? outList[^1].TimestampMs : 0UL;
        foreach (var frame in SnapshotFrames())
        {
            if (frame.TimestampMs < since || frame.TimestampMs <= lastHistTs) continue;
            if (frame.Nodes.TryGetValue(uuid, out var entry) && entry.Online && entry.HasMetrics)
                outList.Add(new ScalarPoint(frame.TimestampMs, Math.Clamp(entry.Cpu, 0, 100)));
        }
        return DownsampleScalar(outList, maxPoints);
    }

    public List<ScalarPoint> AggregateLatencySeries(
        int rangeSecs,
        IReadOnlyDictionary<string, PingData> pingRecords,
        ulong? nowMs = null,
        int maxPoints = 180)
    {
        var now = nowMs ?? ProbeFormat.NowMs();
        var span = (ulong)Math.Max(0, rangeSecs) * 1000UL;
        var since = now > span ? now - span : 0;
        var bucketMs = BucketWidthMs(rangeSecs);

        var series = BucketLatencyPoints(pingRecords.Values.SelectMany(v => v.Points), since, bucketMs);
        var lastHistTs = series.Count > 0 ? series[^1].TimestampMs : 0UL;
        foreach (var frame in SnapshotFrames())
        {
            if (frame.TimestampMs < since || frame.TimestampMs <= lastHistTs) continue;
            double sum = 0;
            int cnt = 0;
            foreach (var e in frame.Nodes.Values)
            {
                if (e.Online && e.LatencyMs is { } v && double.IsFinite(v) && v >= 0)
                {
                    sum += v;
                    cnt++;
                }
            }
            if (cnt > 0) series.Add(new ScalarPoint(frame.TimestampMs, sum / cnt));
        }
        return DownsampleScalar(series, maxPoints);
    }

    public List<ScalarPoint> NodeLatencySeries(
        string uuid,
        int rangeSecs,
        PingData? pingData,
        ulong? nowMs = null,
        int maxPoints = 180)
    {
        var now = nowMs ?? ProbeFormat.NowMs();
        var span = (ulong)Math.Max(0, rangeSecs) * 1000UL;
        var since = now > span ? now - span : 0;
        var bucketMs = BucketWidthMs(rangeSecs);

        var series = BucketLatencyPoints(pingData?.Points ?? [], since, bucketMs);
        var lastHistTs = series.Count > 0 ? series[^1].TimestampMs : 0UL;
        foreach (var frame in SnapshotFrames())
        {
            if (frame.TimestampMs < since || frame.TimestampMs <= lastHistTs) continue;
            if (frame.Nodes.TryGetValue(uuid, out var e) && e.Online && e.LatencyMs is { } v && double.IsFinite(v) && v >= 0)
                series.Add(new ScalarPoint(frame.TimestampMs, v));
        }
        return DownsampleScalar(series, maxPoints);
    }

    public List<ScalarPoint> AggregateLossSeries(
        int rangeSecs,
        IReadOnlyDictionary<string, PingData> pingRecords,
        ulong? nowMs = null,
        int maxPoints = 180)
    {
        var now = nowMs ?? ProbeFormat.NowMs();
        var span = (ulong)Math.Max(0, rangeSecs) * 1000UL;
        var since = now > span ? now - span : 0;
        var bucketMs = BucketWidthMs(rangeSecs);

        var series = BucketLossPoints(pingRecords.Values.SelectMany(v => v.Points), since, bucketMs);
        var lastHistTs = series.Count > 0 ? series[^1].TimestampMs : 0UL;
        foreach (var frame in SnapshotFrames())
        {
            if (frame.TimestampMs < since || frame.TimestampMs <= lastHistTs) continue;
            double sum = 0;
            int cnt = 0;
            foreach (var e in frame.Nodes.Values)
            {
                if (e.Online && e.LossPct is { } v && double.IsFinite(v) && v >= 0)
                {
                    sum += v;
                    cnt++;
                }
            }
            if (cnt > 0) series.Add(new ScalarPoint(frame.TimestampMs, Math.Clamp(sum / cnt, 0, 100)));
        }
        return DownsampleScalar(series, maxPoints);
    }

    public List<ScalarPoint> NodeLossSeries(
        string uuid,
        int rangeSecs,
        PingData? pingData,
        ulong? nowMs = null,
        int maxPoints = 180)
    {
        var now = nowMs ?? ProbeFormat.NowMs();
        var span = (ulong)Math.Max(0, rangeSecs) * 1000UL;
        var since = now > span ? now - span : 0;
        var bucketMs = BucketWidthMs(rangeSecs);

        var series = BucketLossPoints(pingData?.Points ?? [], since, bucketMs);
        var lastHistTs = series.Count > 0 ? series[^1].TimestampMs : 0UL;
        foreach (var frame in SnapshotFrames())
        {
            if (frame.TimestampMs < since || frame.TimestampMs <= lastHistTs) continue;
            if (frame.Nodes.TryGetValue(uuid, out var e) && e.Online && e.LossPct is { } v && double.IsFinite(v) && v >= 0)
                series.Add(new ScalarPoint(frame.TimestampMs, Math.Clamp(v, 0, 100)));
        }
        return DownsampleScalar(series, maxPoints);
    }

    private static List<ScalarPoint> BucketLatencyPoints(IEnumerable<PingPoint> points, ulong since, ulong bucketMs)
    {
        var buckets = new SortedDictionary<ulong, (double sum, int count)>();
        foreach (var p in points)
        {
            if (p.TimestampMs < since || !double.IsFinite(p.LatencyMs) || p.LatencyMs < 0) continue;
            var key = (p.TimestampMs / bucketMs) * bucketMs;
            buckets.TryGetValue(key, out var cur);
            buckets[key] = (cur.sum + p.LatencyMs, cur.count + 1);
        }
        return buckets.Select(kv => new ScalarPoint(kv.Key, kv.Value.sum / kv.Value.count)).ToList();
    }

    private static List<ScalarPoint> BucketLossPoints(IEnumerable<PingPoint> points, ulong since, ulong bucketMs)
    {
        var buckets = new SortedDictionary<ulong, (double sum, int count)>();
        foreach (var p in points)
        {
            if (p.TimestampMs < since) continue;
            var share = p.LossShare ?? (p.LatencyMs < 0 ? 1.0 : 0.0);
            if (!double.IsFinite(share)) continue;
            var key = (p.TimestampMs / bucketMs) * bucketMs;
            buckets.TryGetValue(key, out var cur);
            buckets[key] = (cur.sum + Math.Clamp(share * 100.0, 0, 100), cur.count + 1);
        }
        return buckets.Select(kv => new ScalarPoint(kv.Key, kv.Value.sum / kv.Value.count)).ToList();
    }

    public static List<NetPoint> Downsample(List<NetPoint> points, int maxPoints)
    {
        if (points.Count <= maxPoints || maxPoints <= 0) return points;
        int step = (points.Count + maxPoints - 1) / maxPoints;
        var result = new List<NetPoint>(maxPoints);
        for (int i = 0; i < points.Count; i += step)
        {
            int end = Math.Min(i + step, points.Count);
            int count = end - i;
            double up = 0, down = 0;
            bool anyOnline = false;
            for (int j = i; j < end; j++)
            {
                up += points[j].Up;
                down += points[j].Down;
                if (points[j].Online) anyOnline = true;
            }
            var midTs = points[i + count / 2].TimestampMs;
            result.Add(new NetPoint(midTs, up / count, down / count, anyOnline));
        }
        return result;
    }

    public static List<ScalarPoint> DownsampleScalar(List<ScalarPoint> points, int maxPoints)
    {
        if (points.Count <= maxPoints || maxPoints <= 0) return points;
        int step = (points.Count + maxPoints - 1) / maxPoints;
        var result = new List<ScalarPoint>(maxPoints);
        for (int i = 0; i < points.Count; i += step)
        {
            int end = Math.Min(i + step, points.Count);
            int count = end - i;
            double sum = 0;
            for (int j = i; j < end; j++) sum += points[j].Value;
            var midTs = points[i + count / 2].TimestampMs;
            result.Add(new ScalarPoint(midTs, sum / count));
        }
        return result;
    }
}

public enum ProbeErrorKind
{
    Unauthorized,
    Forbidden,
    Message
}

public sealed class ProbeException : Exception
{
    public ProbeErrorKind Kind { get; }

    public ProbeException(ProbeErrorKind kind, string message) : base(message)
    {
        Kind = kind;
    }

    public static ProbeException Unauthorized(string message) => new(ProbeErrorKind.Unauthorized, message);
    public static ProbeException Forbidden(string message) => new(ProbeErrorKind.Forbidden, message);
    public static ProbeException Fail(string message) => new(ProbeErrorKind.Message, message);
}

public static class ProbeFormat
{
    public static ulong NowMs() => (ulong)Math.Max(0, DateTimeOffset.UtcNow.ToUnixTimeMilliseconds());

    public static string NormalizeBaseUrl(string raw)
    {
        var trimmed = (raw ?? "").Trim().TrimEnd('/');
        if (string.IsNullOrEmpty(trimmed))
            throw ProbeException.Fail("后端地址为空");

        var withScheme = trimmed.Contains("://", StringComparison.Ordinal) ? trimmed : "https://" + trimmed;
        if (!Uri.TryCreate(withScheme, UriKind.Absolute, out var uri)
            || (uri.Scheme != "http" && uri.Scheme != "https")
            || string.IsNullOrEmpty(uri.Host))
        {
            throw ProbeException.Fail($"无法解析后端地址：{trimmed}");
        }
        return withScheme;
    }

    public static string Origin(string baseUrl)
    {
        if (!Uri.TryCreate(baseUrl, UriKind.Absolute, out var uri)) return baseUrl;
        if (uri.IsDefaultPort) return $"{uri.Scheme}://{uri.Host}";
        return $"{uri.Scheme}://{uri.Host}:{uri.Port}";
    }

    public static Uri WebSocketUri(string baseUrl, string path)
    {
        var normalized = NormalizeBaseUrl(baseUrl);
        string wsBase;
        if (normalized.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
            wsBase = "wss://" + normalized["https://".Length..];
        else if (normalized.StartsWith("http://", StringComparison.OrdinalIgnoreCase))
            wsBase = "ws://" + normalized["http://".Length..];
        else
            throw ProbeException.Fail("不支持的协议");

        if (!Uri.TryCreate(wsBase + path, UriKind.Absolute, out var uri))
            throw ProbeException.Fail("无法构造 WebSocket 地址");
        return uri;
    }

    public static ulong NormalizeTimestampMs(ulong ts)
    {
        if (ts == 0) return 0;
        return ts < 10_000_000_000UL ? ts * 1000UL : ts;
    }

    public static string CompactRate(double bps)
    {
        const double kb = 1024.0;
        const double mb = kb * 1024.0;
        const double gb = mb * 1024.0;
        if (!double.IsFinite(bps) || bps < 0) return "0 B/s";
        if (bps < kb) return string.Format(CultureInfo.InvariantCulture, "{0:0} B/s", bps);
        if (bps < mb) return string.Format(CultureInfo.InvariantCulture, "{0:0} KB/s", bps / kb);
        if (bps < gb)
        {
            var v = bps / mb;
            return v < 100
                ? string.Format(CultureInfo.InvariantCulture, "{0:0.0} MB/s", v)
                : string.Format(CultureInfo.InvariantCulture, "{0:0} MB/s", v);
        }
        var g = bps / gb;
        return g < 100
            ? string.Format(CultureInfo.InvariantCulture, "{0:0.0} GB/s", g)
            : string.Format(CultureInfo.InvariantCulture, "{0:0} GB/s", g);
    }

    public static string Rate(double bps)
    {
        const double kb = 1024.0;
        const double mb = kb * 1024.0;
        const double gb = mb * 1024.0;
        if (!double.IsFinite(bps) || bps < 0) return "0 B/s";
        if (bps < kb) return string.Format(CultureInfo.InvariantCulture, "{0:0} B/s", bps);
        if (bps < mb) return string.Format(CultureInfo.InvariantCulture, "{0:0.0} KB/s", bps / kb);
        if (bps < gb) return string.Format(CultureInfo.InvariantCulture, "{0:0.00} MB/s", bps / mb);
        return string.Format(CultureInfo.InvariantCulture, "{0:0.00} GB/s", bps / gb);
    }

    public static string Bytes(ulong count)
    {
        double value = count;
        const double kb = 1024.0;
        const double mb = kb * 1024.0;
        const double gb = mb * 1024.0;
        const double tb = gb * 1024.0;
        if (value < kb) return $"{count} B";
        if (value < mb) return string.Format(CultureInfo.InvariantCulture, "{0:0.0} KB", value / kb);
        if (value < gb) return string.Format(CultureInfo.InvariantCulture, "{0:0.0} MB", value / mb);
        if (value < tb) return string.Format(CultureInfo.InvariantCulture, "{0:0.00} GB", value / gb);
        return string.Format(CultureInfo.InvariantCulture, "{0:0.00} TB", value / tb);
    }

    public static string Uptime(ulong secs)
    {
        if (secs == 0) return "—";
        var d = secs / 86400;
        var h = (secs % 86400) / 3600;
        var m = (secs % 3600) / 60;
        if (d > 0) return $"{d}天{h}小时";
        if (h > 0) return $"{h}小时{m}分";
        return $"{m}分钟";
    }

    public static int? RemainingDays(string? expiredAt, DateTime? now = null)
    {
        var raw = expiredAt?.Trim();
        if (string.IsNullOrEmpty(raw) || raw.Length < 10) return null;
        var prefix = raw[..10];
        if (!DateTime.TryParseExact(prefix, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var dt))
            return null;
        var target = new DateTime(dt.Year, dt.Month, dt.Day, 23, 59, 59, DateTimeKind.Local);
        var current = now ?? DateTime.Now;
        var diff = (target - current).TotalDays;
        return (int)Math.Ceiling(diff);
    }

    public static string ExpiryBadge(string? expiredAt, DateTime? now = null)
    {
        var days = RemainingDays(expiredAt, now);
        if (days is null) return "—";
        if (days < 0) return "已过期";
        if (days == 0) return "今天到期";
        if (days > 3650) return "长期";
        return $"{days}天";
    }

    public static string RegionBadge(string region)
    {
        var trimmed = (region ?? "").Trim();
        if (string.IsNullOrEmpty(trimmed)) return "GL";
        if (trimmed.Length == 2 && char.IsAsciiLetter(trimmed[0]) && char.IsAsciiLetter(trimmed[1]))
            return trimmed.ToUpperInvariant();
        // If already an emoji flag (two regional indicator surrogate pairs), extract ASCII ISO code for crisp Windows badge.
        var runes = trimmed.EnumerateRunes().ToList();
        if (runes.Count == 2 && runes.All(r => r.Value is >= 0x1F1E6 and <= 0x1F1FF))
        {
            char c1 = (char)('A' + (runes[0].Value - 0x1F1E6));
            char c2 = (char)('A' + (runes[1].Value - 0x1F1E6));
            return $"{c1}{c2}";
        }
        return trimmed.Length > 3 ? trimmed[..2].ToUpperInvariant() : trimmed.ToUpperInvariant();
    }

    private static readonly Dictionary<string, string> CommonRegions = new(StringComparer.OrdinalIgnoreCase)
    {
        ["CN"] = "中国", ["HK"] = "香港", ["TW"] = "台湾", ["MO"] = "澳门",
        ["JP"] = "日本", ["SG"] = "新加坡", ["KR"] = "韩国", ["US"] = "美国",
        ["GB"] = "英国", ["UK"] = "英国", ["DE"] = "德国", ["FR"] = "法国",
        ["NL"] = "荷兰", ["RU"] = "俄罗斯", ["CA"] = "加拿大", ["AU"] = "澳大利亚",
        ["IN"] = "印度", ["MY"] = "马来西亚", ["TH"] = "泰国", ["VN"] = "越南",
        ["PH"] = "菲律宾", ["ID"] = "印度尼西亚", ["CH"] = "瑞士", ["SE"] = "瑞典",
        ["FI"] = "芬兰", ["NO"] = "挪威", ["PL"] = "波兰", ["IT"] = "意大利",
        ["ES"] = "西班牙", ["TR"] = "土耳其", ["AE"] = "阿联酋", ["BR"] = "巴西",
        ["LU"] = "卢森堡", ["IE"] = "爱尔兰", ["AT"] = "奥地利", ["CZ"] = "捷克"
    };

    public static string GroupDisplayName(string group)
    {
        var trimmed = (group ?? "").Trim();
        if (string.IsNullOrEmpty(trimmed)) return "未分组";
        if (trimmed.Length == 2 && char.IsAsciiLetter(trimmed[0]) && char.IsAsciiLetter(trimmed[1]))
        {
            var upper = trimmed.ToUpperInvariant();
            if (CommonRegions.TryGetValue(upper, out var cn)) return cn;
            try
            {
                return new RegionInfo(upper).DisplayName;
            }
            catch
            {
                return upper;
            }
        }
        return trimmed;
    }
}
