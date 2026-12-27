using System.Globalization;
using System.Text.Json;

namespace ProbeBar.Core.Providers;

public static class KomariProvider
{
    public const string TrafficPeriod = "累计";
    public const string NeedsApiKey = "HTTP 401：站点为私有模式，请在设置中填写 API Key（管理后台 → 设置 → API Key）";

    public sealed record ClientInfo(
        string Uuid,
        string Name,
        string Region,
        string Os,
        string Arch,
        string Group,
        List<string> Tags,
        ulong TrafficLimit,
        string TrafficLimitType,
        string? ExpiredAt);

    public static List<string> SplitTags(string raw) =>
        (raw ?? "").Split(';', StringSplitOptions.RemoveEmptyEntries)
            .Select(s => s.Trim())
            .Where(s => s.Length > 0)
            .ToList();

    public static ulong TrafficUsed(string limitType, ulong totalUp, ulong totalDown) =>
        (limitType ?? "").ToLowerInvariant() switch
        {
            "sum" => totalUp > ulong.MaxValue - totalDown ? ulong.MaxValue : totalUp + totalDown,
            "min" => Math.Min(totalUp, totalDown),
            "up" => totalUp,
            "down" => totalDown,
            _ => Math.Max(totalUp, totalDown)
        };

    public static Dictionary<string, ClientInfo> ParseNodes(byte[] data)
    {
        using var doc = JsonDocument.Parse(data);
        var root = doc.RootElement;
        if (root.ValueKind != JsonValueKind.Object
            || JsonHelpers.GetString(root, "status") != "success"
            || !root.TryGetProperty("data", out var listEl)
            || listEl.ValueKind != JsonValueKind.Array)
        {
            throw ProbeException.Fail("解析 Komari /api/nodes 失败");
        }

        var map = new Dictionary<string, ClientInfo>(StringComparer.Ordinal);
        foreach (var item in listEl.EnumerateArray())
        {
            var uuid = JsonHelpers.GetString(item, "uuid");
            if (string.IsNullOrEmpty(uuid)) continue;
            var rawName = JsonHelpers.GetString(item, "name").Trim();
            var name = string.IsNullOrEmpty(rawName) ? $"节点 {uuid[..Math.Min(8, uuid.Length)]}" : rawName;
            var exp = JsonHelpers.GetStringAny(item, "expired_at", "expiredAt").Trim();
            map[uuid] = new ClientInfo(
                Uuid: uuid,
                Name: name,
                Region: JsonHelpers.GetString(item, "region"),
                Os: JsonHelpers.GetStringAny(item, "os", "osAlias", "osName"),
                Arch: JsonHelpers.GetString(item, "arch"),
                Group: JsonHelpers.GetString(item, "group"),
                Tags: SplitTags(JsonHelpers.GetString(item, "tags")),
                TrafficLimit: JsonHelpers.GetUInt64Any(item, "traffic_limit", "trafficLimit"),
                TrafficLimitType: JsonHelpers.GetStringAny(item, "traffic_limit_type", "trafficLimitType"),
                ExpiredAt: string.IsNullOrEmpty(exp) ? null : exp);
        }
        return map;
    }

    public static NodeSnapshot Snapshot(ClientInfo info, bool online, JsonElement? report)
    {
        double cpu = 0, netUp = 0, netDown = 0;
        ulong ramUsed = 0, ramTotal = 0, swapUsed = 0, swapTotal = 0;
        ulong diskUsed = 0, diskTotal = 0, totalUp = 0, totalDown = 0;
        ulong tcp = 0, udp = 0, uptime = 0;

        if (report is { ValueKind: JsonValueKind.Object } r)
        {
            if (r.TryGetProperty("cpu", out var cpuObj)) cpu = JsonHelpers.GetDouble(cpuObj, "usage");
            if (r.TryGetProperty("ram", out var ramObj))
            {
                ramUsed = JsonHelpers.GetUInt64(ramObj, "used");
                ramTotal = JsonHelpers.GetUInt64(ramObj, "total");
            }
            if (r.TryGetProperty("swap", out var swapObj))
            {
                swapUsed = JsonHelpers.GetUInt64(swapObj, "used");
                swapTotal = JsonHelpers.GetUInt64(swapObj, "total");
            }
            if (r.TryGetProperty("disk", out var diskObj))
            {
                diskUsed = JsonHelpers.GetUInt64(diskObj, "used");
                diskTotal = JsonHelpers.GetUInt64(diskObj, "total");
            }
            if (r.TryGetProperty("network", out var netObj))
            {
                netUp = JsonHelpers.GetDouble(netObj, "up");
                netDown = JsonHelpers.GetDouble(netObj, "down");
                totalUp = JsonHelpers.GetUInt64Any(netObj, "totalUp", "total_up");
                totalDown = JsonHelpers.GetUInt64Any(netObj, "totalDown", "total_down");
            }
            if (r.TryGetProperty("connections", out var connObj))
            {
                tcp = JsonHelpers.GetUInt64(connObj, "tcp");
                udp = JsonHelpers.GetUInt64(connObj, "udp");
            }
            uptime = JsonHelpers.GetUInt64(r, "uptime");
        }

        return new NodeSnapshot
        {
            Uuid = info.Uuid,
            Name = info.Name,
            Online = online,
            HasMetrics = true,
            Region = info.Region,
            Os = info.Os,
            Arch = info.Arch,
            Group = info.Group,
            Tags = info.Tags,
            CpuUsage = cpu,
            RamUsed = ramUsed,
            RamTotal = ramTotal,
            SwapUsed = swapUsed,
            SwapTotal = swapTotal,
            DiskUsed = diskUsed,
            DiskTotal = diskTotal,
            NetUp = netUp,
            NetDown = netDown,
            TotalUp = totalUp,
            TotalDown = totalDown,
            TrafficLimit = info.TrafficLimit,
            TrafficUsed = TrafficUsed(info.TrafficLimitType, totalUp, totalDown),
            TrafficPeriod = TrafficPeriod,
            ExpiredAt = info.ExpiredAt,
            Tcp = tcp,
            Udp = udp,
            UptimeSecs = uptime
        };
    }

    private static Dictionary<string, string>? BearerHeaders(string apiKey) =>
        string.IsNullOrEmpty(apiKey) ? null : new Dictionary<string, string> { ["Authorization"] = $"Bearer {apiKey}" };

    public static async Task<Dictionary<string, ClientInfo>> FetchNodesAsync(
        ProbeHttpClient client, string baseUrl, string apiKey, CancellationToken ct)
    {
        var (status, data) = await client.GetAsync($"{baseUrl}/api/nodes", BearerHeaders(apiKey), ct);
        if (status == 401) throw ProbeException.Unauthorized(NeedsApiKey);
        if (status is < 200 or >= 300) throw ProbeException.Fail($"请求 /api/nodes 失败：HTTP {status}");
        return ParseNodes(data);
    }

    public static async Task<string> FetchVersionAsync(ProbeHttpClient client, string baseUrl, CancellationToken ct)
    {
        try
        {
            var (status, data) = await client.GetAsync($"{baseUrl}/api/version", null, ct);
            if (status is < 200 or >= 300) return "";
            using var doc = JsonDocument.Parse(data);
            return JsonHelpers.GetString(doc.RootElement, "version");
        }
        catch
        {
            return "";
        }
    }

    public static async Task<PingData?> FetchPingAsync(
        ProbeHttpClient client, string baseUrl, string apiKey, string uuid, int hours, CancellationToken ct)
    {
        try
        {
            var url = $"{baseUrl}/api/records/ping?uuid={Uri.EscapeDataString(uuid)}&hours={hours}";
            var (status, data) = await client.GetAsync(url, BearerHeaders(apiKey), ct);
            if (status is < 200 or >= 300) return null;

            using var doc = JsonDocument.Parse(data);
            if (!doc.RootElement.TryGetProperty("data", out var inner)
                || !inner.TryGetProperty("records", out var recs)
                || recs.ValueKind != JsonValueKind.Array)
                return null;

            var points = new List<PingPoint>();
            foreach (var r in recs.EnumerateArray())
            {
                if (!r.TryGetProperty("value", out var vEl) || JsonHelpers.OptionalDouble(vEl) is not { } v) continue;
                var taskId = JsonHelpers.GetUInt64(r, "task_id");
                var timeStr = JsonHelpers.GetString(r, "time");
                if (!DateTimeOffset.TryParse(timeStr, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out var dto))
                    continue;
                var ts = (ulong)Math.Max(0, dto.ToUnixTimeMilliseconds());
                points.Add(new PingPoint(ts, v, taskId, v < 0 ? 1.0 : 0.0));
            }
            points.Sort((a, b) => a.TimestampMs.CompareTo(b.TimestampMs));
            return new PingData(points, PingSummarizer.Summarize(points));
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
        if (string.IsNullOrEmpty(settings.Credential))
        {
            if (await RunWsLoopAsync(client, baseUrl, settings, publish, ct))
                return;
        }
        await RunHttpLoopAsync(client, baseUrl, settings, publish, ct);
    }

    private static async Task<bool> RunWsLoopAsync(
        ProbeHttpClient client,
        string baseUrl,
        AppSettings settings,
        Func<MonitorSnapshot, Task> publish,
        CancellationToken ct)
    {
        Uri wsUri;
        try { wsUri = ProbeFormat.WebSocketUri(baseUrl, "/api/clients"); }
        catch { return false; }

        Dictionary<string, ClientInfo> nodes;
        try { nodes = await FetchNodesAsync(client, baseUrl, settings.Credential, ct); }
        catch { nodes = new Dictionary<string, ClientInfo>(); }
        var lastNodesAt = DateTime.UtcNow;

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
        var interval = Math.Max(settings.PollIntervalSecs, 1);

        while (!ct.IsCancellationRequested)
        {
            if ((DateTime.UtcNow - lastNodesAt).TotalSeconds >= 60)
            {
                try { nodes = await FetchNodesAsync(client, baseUrl, settings.Credential, ct); } catch { }
                lastNodesAt = DateTime.UtcNow;
            }
            try
            {
                await ProbeHttpClient.SendTextAsync(ws, "get", ct);
                var text = await ProbeHttpClient.ReceiveTextAsync(ws, ct);
                if (text is null) return ct.IsCancellationRequested;

                using var doc = JsonDocument.Parse(text);
                if (doc.RootElement.TryGetProperty("data", out var payload) && payload.ValueKind == JsonValueKind.Object)
                {
                    var onlineSet = new HashSet<string>(StringComparer.Ordinal);
                    if (payload.TryGetProperty("online", out var onEl) && onEl.ValueKind == JsonValueKind.Array)
                    {
                        foreach (var u in onEl.EnumerateArray())
                        {
                            var s = u.GetString();
                            if (!string.IsNullOrEmpty(s)) onlineSet.Add(s);
                        }
                    }
                    payload.TryGetProperty("data", out var liveMap);

                    var snaps = nodes.Values
                        .Select(info =>
                        {
                            JsonElement? rep = (liveMap.ValueKind == JsonValueKind.Object && liveMap.TryGetProperty(info.Uuid, out var r))
                                ? r : null;
                            return Snapshot(info, onlineSet.Contains(info.Uuid), rep);
                        })
                        .OrderBy(n => n.Name, StringComparer.CurrentCultureIgnoreCase)
                        .ToList();

                    await publish(new MonitorSnapshot(true, null, ProviderKind.Komari, TransportMode.WebSocket, "", snaps));
                }
            }
            catch
            {
                return ct.IsCancellationRequested;
            }
            await Task.Delay(TimeSpan.FromSeconds(interval), ct);
        }
        return true;
    }

    private static async Task RunHttpLoopAsync(
        ProbeHttpClient client,
        string baseUrl,
        AppSettings settings,
        Func<MonitorSnapshot, Task> publish,
        CancellationToken ct)
    {
        var nodes = await FetchNodesAsync(client, baseUrl, settings.Credential, ct);
        var lastNodesAt = DateTime.UtcNow;
        var interval = Math.Max(settings.PollIntervalSecs, 1);
        var headers = BearerHeaders(settings.Credential);

        while (!ct.IsCancellationRequested)
        {
            if ((DateTime.UtcNow - lastNodesAt).TotalSeconds >= 60)
            {
                nodes = await FetchNodesAsync(client, baseUrl, settings.Credential, ct);
                lastNodesAt = DateTime.UtcNow;
            }

            var tasks = nodes.Values.Select(async info =>
            {
                try
                {
                    var (status, data) = await client.GetAsync($"{baseUrl}/api/recent/{Uri.EscapeDataString(info.Uuid)}", headers, ct);
                    if (status is < 200 or >= 300) return Snapshot(info, false, null);
                    using var doc = JsonDocument.Parse(data);
                    if (doc.RootElement.TryGetProperty("data", out var arr) && arr.ValueKind == JsonValueKind.Array && arr.GetArrayLength() > 0)
                    {
                        var latest = arr[arr.GetArrayLength() - 1];
                        return Snapshot(info, true, latest);
                    }
                }
                catch { }
                return Snapshot(info, false, null);
            });

            var snaps = (await Task.WhenAll(tasks))
                .OrderBy(n => n.Name, StringComparer.CurrentCultureIgnoreCase)
                .ToList();

            await publish(new MonitorSnapshot(true, null, ProviderKind.Komari, TransportMode.Http, "", snaps));
            await Task.Delay(TimeSpan.FromSeconds(interval), ct);
        }
    }
}
