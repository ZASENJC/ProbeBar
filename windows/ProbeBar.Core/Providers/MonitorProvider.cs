using System.Text;
using System.Text.Json;

namespace ProbeBar.Core.Providers;

public static class MonitorProvider
{
    public const string UuidPrefix = "m:";
    public const string TrafficPeriod = "本月";
    public const string NeedsPublicPage = "站点未开启公开页；极简探针仅支持可匿名访问的公开站点";

    public static List<NodeSnapshot> ParseFrame(byte[] data)
    {
        using var doc = JsonDocument.Parse(data);
        var root = doc.RootElement;
        if (root.ValueKind != JsonValueKind.Object
            || !root.TryGetProperty("nodes", out var rawNodes)
            || rawNodes.ValueKind != JsonValueKind.Array)
        {
            throw ProbeException.Fail("解析极简探针 /api/nodes 失败");
        }

        var list = new List<NodeSnapshot>();
        foreach (var item in rawNodes.EnumerateArray())
        {
            var id = JsonHelpers.GetInt(item, "id");
            var rawName = JsonHelpers.GetString(item, "name").Trim();
            var name = string.IsNullOrEmpty(rawName) ? $"节点 {id}" : rawName;
            bool online = item.TryGetProperty("online", out var onEl) && (JsonHelpers.StrictBool(onEl) ?? false);
            var country = JsonHelpers.GetString(item, "country");
            bool hasMetrics = item.TryGetProperty("metrics", out var m) && m.ValueKind == JsonValueKind.Object;
            var exp = JsonHelpers.GetString(item, "expires_at").Trim();

            list.Add(new NodeSnapshot
            {
                Uuid = $"{UuidPrefix}{id}",
                Name = name,
                Online = online,
                HasMetrics = hasMetrics,
                Region = country,
                Os = JsonHelpers.GetString(item, "os"),
                Group = country,
                Tags = [],
                CpuUsage = hasMetrics ? JsonHelpers.GetDouble(m, "cpu") : 0,
                RamUsed = hasMetrics ? JsonHelpers.GetUInt64(m, "mem_used") : 0,
                RamTotal = hasMetrics ? JsonHelpers.GetUInt64(m, "mem_total") : 0,
                SwapUsed = hasMetrics ? JsonHelpers.GetUInt64(m, "swap_used") : 0,
                SwapTotal = hasMetrics ? JsonHelpers.GetUInt64(m, "swap_total") : 0,
                DiskUsed = hasMetrics ? JsonHelpers.GetUInt64(m, "disk_used") : 0,
                DiskTotal = hasMetrics ? JsonHelpers.GetUInt64(m, "disk_total") : 0,
                NetUp = hasMetrics ? JsonHelpers.GetDouble(m, "net_tx") : 0,
                NetDown = hasMetrics ? JsonHelpers.GetDouble(m, "net_rx") : 0,
                TotalUp = JsonHelpers.GetUInt64(item, "total_tx"),
                TotalDown = JsonHelpers.GetUInt64(item, "total_rx"),
                TrafficLimit = JsonHelpers.GetUInt64(item, "traffic_limit"),
                TrafficUsed = JsonHelpers.GetUInt64(item, "month_used"),
                TrafficPeriod = TrafficPeriod,
                ExpiredAt = string.IsNullOrEmpty(exp) ? null : exp,
                Tcp = hasMetrics ? JsonHelpers.GetUInt64(m, "tcp") : 0,
                Udp = hasMetrics ? JsonHelpers.GetUInt64(m, "udp") : 0,
                UptimeSecs = hasMetrics ? JsonHelpers.GetUInt64(m, "uptime") : 0
            });
        }
        return list.OrderBy(n => n.Name, StringComparer.CurrentCultureIgnoreCase).ToList();
    }

    public static async Task<string> FetchSiteNameAsync(ProbeHttpClient client, string baseUrl, CancellationToken ct)
    {
        try
        {
            var (status, data) = await client.GetAsync($"{baseUrl}/api/me", null, ct);
            if (status is < 200 or >= 300) return "";
            using var doc = JsonDocument.Parse(data);
            return JsonHelpers.GetString(doc.RootElement, "site_name").Trim();
        }
        catch
        {
            return "";
        }
    }

    public static async Task<PingData?> FetchPingAsync(
        ProbeHttpClient client, string baseUrl, string uuid, int hours, CancellationToken ct)
    {
        if (!uuid.StartsWith(UuidPrefix, StringComparison.Ordinal)) return null;
        var id = uuid[UuidPrefix.Length..];
        try
        {
            var url = $"{baseUrl}/api/nodes/{Uri.EscapeDataString(id)}/metrics?hours={hours}&points={hours * 60}&series=ping";
            var (status, data) = await client.GetAsync(url, null, ct);
            if (status is < 200 or >= 300) return null;

            using var doc = JsonDocument.Parse(data);
            var root = doc.RootElement;
            if (!root.TryGetProperty("ping", out var rows) || rows.ValueKind != JsonValueKind.Array)
                return PingData.Empty;

            var points = new List<PingPoint>();
            var latestByTask = new Dictionary<ulong, (ulong Ts, double Lat)>();
            var taskKeys = new HashSet<string>(StringComparer.Ordinal);

            foreach (var row in rows.EnumerateArray())
            {
                var taskId = JsonHelpers.GetUInt64(row, "task_id");
                var tsSec = JsonHelpers.GetUInt64(row, "ts");
                double? lat = row.TryGetProperty("latency", out var latEl) ? JsonHelpers.OptionalDouble(latEl) : null;
                double? bucketLoss = row.TryGetProperty("loss", out var lossEl) ? JsonHelpers.OptionalDouble(lossEl) : null;
                double lossShare = bucketLoss is { } pct ? Math.Clamp(pct / 100.0, 0, 1) : (lat is null ? 1.0 : 0.0);

                points.Add(new PingPoint(tsSec * 1000UL, lat ?? -1.0, taskId, lossShare));
                taskKeys.Add(taskId.ToString());
                if (lat is { } lv)
                {
                    if (!latestByTask.TryGetValue(taskId, out var prev) || tsSec >= prev.Ts)
                        latestByTask[taskId] = (tsSec, lv);
                }
            }
            points.Sort((a, b) => a.TimestampMs.CompareTo(b.TimestampMs));

            double? latency = latestByTask.Count > 0 ? latestByTask.Values.Average(v => v.Lat) : null;

            var probeKeys = new List<string>();
            if (root.TryGetProperty("probes", out var probesEl) && probesEl.ValueKind == JsonValueKind.Object)
            {
                foreach (var prop in probesEl.EnumerateObject()) probeKeys.Add(prop.Name);
            }
            if (probeKeys.Count == 0) probeKeys.AddRange(taskKeys);

            double? loss = null;
            if (probeKeys.Count > 0 && root.TryGetProperty("loss", out var lossMap) && lossMap.ValueKind == JsonValueKind.Object)
            {
                loss = probeKeys.Average(k => JsonHelpers.GetDouble(lossMap, k) / 100.0);
            }
            return new PingData(points, new PingSummary(latency, loss));
        }
        catch
        {
            return null;
        }
    }

    public static async Task RunSessionAsync(
        ProbeHttpClient client,
        string baseUrl,
        AppSettings settings,
        Func<MonitorSnapshot, Task> publish,
        CancellationToken ct)
    {
        var siteName = await FetchSiteNameAsync(client, baseUrl, ct);
        if (settings.PollIntervalSecs <= 3)
        {
            if (await RunWsLoopAsync(client, baseUrl, siteName, publish, ct))
                return;
        }
        await RunHttpLoopAsync(client, baseUrl, settings, siteName, publish, ct);
    }

    private static async Task<bool> RunWsLoopAsync(
        ProbeHttpClient client,
        string baseUrl,
        string siteName,
        Func<MonitorSnapshot, Task> publish,
        CancellationToken ct)
    {
        Uri wsUri;
        try { wsUri = ProbeFormat.WebSocketUri(baseUrl, "/api/ws"); }
        catch { return false; }

        System.Net.WebSockets.ClientWebSocket ws;
        try
        {
            ws = await client.ConnectWebSocketAsync(wsUri, new Dictionary<string, string> { ["Origin"] = ProbeFormat.Origin(baseUrl) }, ct);
        }
        catch
        {
            return ct.IsCancellationRequested;
        }

        using var _ = ws;
        while (!ct.IsCancellationRequested)
        {
            try
            {
                var text = await ProbeHttpClient.ReceiveTextAsync(ws, ct);
                if (text is null) return ct.IsCancellationRequested;
                var nodes = ParseFrame(Encoding.UTF8.GetBytes(text));
                await publish(new MonitorSnapshot(true, null, ProviderKind.Monitor, TransportMode.WebSocket, siteName, nodes));
            }
            catch
            {
                return ct.IsCancellationRequested;
            }
        }
        return true;
    }

    private static async Task RunHttpLoopAsync(
        ProbeHttpClient client,
        string baseUrl,
        AppSettings settings,
        string siteName,
        Func<MonitorSnapshot, Task> publish,
        CancellationToken ct)
    {
        var interval = Math.Max(settings.PollIntervalSecs, 1);
        while (!ct.IsCancellationRequested)
        {
            var (status, data) = await client.GetAsync($"{baseUrl}/api/nodes", null, ct);
            if (status == 401) throw ProbeException.Unauthorized(NeedsPublicPage);
            if (status is < 200 or >= 300) throw ProbeException.Fail($"请求 /api/nodes 失败：HTTP {status}");
            var nodes = ParseFrame(data);
            await publish(new MonitorSnapshot(true, null, ProviderKind.Monitor, TransportMode.Http, siteName, nodes));
            await Task.Delay(TimeSpan.FromSeconds(interval), ct);
        }
    }
}
