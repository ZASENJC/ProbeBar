using System.Globalization;
using System.Text.Json;

namespace ProbeBar.Core.Providers;

public static class CFSMProvider
{
    public const string UuidPrefix = "cf:";
    public const string TrafficPeriod = "本月";
    public const ulong OnlineThresholdMs = 300_000;
    public const ulong MiB = 1024UL * 1024UL;
    public const int MaxSubscribeIds = 500;

    public const string NeedsAppPassword =
        "HTTP 401：CF-Server-Monitor 为私有站点，请在设置中填写 App 访问口令（后台 → 安全设置 → App 访问口令）";
    public const string NeedsTurnstileBypass =
        "HTTP 403：站点开启了 Turnstile 人机验证，请在设置中填写 App 访问口令以跳过验证（后台 → 安全设置 → App 访问口令）";

    public static readonly string[] ProbeKeys = ["ct", "cu", "cm", "bd", "node_1", "node_2", "node_3", "node_4"];

    public sealed record SiteConfig(
        string Version,
        string SiteTitle,
        bool IsPublic,
        bool TurnstileEnabled,
        Dictionary<string, string> ProbeLabels)
    {
        public static readonly SiteConfig Empty = new("", "", true, false, new Dictionary<string, string>());

        public string LabelFor(string key)
        {
            if (ProbeLabels.TryGetValue(key, out var custom) && !string.IsNullOrWhiteSpace(custom))
                return custom;
            return key switch
            {
                "ct" => "电信",
                "cu" => "联通",
                "cm" => "移动",
                "bd" => "BGP",
                "node_1" => "Node 1",
                "node_2" => "Node 2",
                "node_3" => "Node 3",
                "node_4" => "Node 4",
                _ => key.ToUpperInvariant()
            };
        }

        public SiteConfig MergeLabels(IReadOnlyDictionary<string, string> extra)
        {
            if (extra.Count == 0) return this;
            var merged = new Dictionary<string, string>(ProbeLabels);
            foreach (var (k, v) in extra) merged[k] = v;
            return this with { ProbeLabels = merged };
        }
    }

    public enum ProbeMetricKind { Disabled, Timeout, Value }

    public readonly record struct ProbeMetric(ProbeMetricKind Kind, double NumericValue = 0)
    {
        public static readonly ProbeMetric Disabled = new(ProbeMetricKind.Disabled);
        public static readonly ProbeMetric Timeout = new(ProbeMetricKind.Timeout);
        public static ProbeMetric Of(double v) => new(ProbeMetricKind.Value, v);

        public static ProbeMetric Parse(JsonElement el)
        {
            return el.ValueKind switch
            {
                JsonValueKind.Undefined => Disabled,
                JsonValueKind.Null => Timeout,
                JsonValueKind.True or JsonValueKind.False => Disabled,
                JsonValueKind.Number when el.TryGetDouble(out var d) && double.IsFinite(d) => Of(d),
                JsonValueKind.String => ParseString(el.GetString()),
                _ => Disabled
            };
        }

        private static ProbeMetric ParseString(string? raw)
        {
            var t = raw?.Trim();
            if (string.IsNullOrEmpty(t) || t.Equals("false", StringComparison.OrdinalIgnoreCase))
                return Disabled;
            if (double.TryParse(t, NumberStyles.Float, CultureInfo.InvariantCulture, out var d) && double.IsFinite(d))
                return Of(d);
            return Disabled;
        }
    }

    public sealed class ServerRecord
    {
        public string Id { get; set; } = "";
        public string Name { get; set; } = "";
        public string ServerGroup { get; set; } = "";
        public string Tags { get; set; } = "";
        public string ExpireDate { get; set; } = "";
        public string TrafficLimit { get; set; } = "";
        public string TrafficCalcType { get; set; } = "";
        public int SortOrder { get; set; }
        public double Cpu { get; set; }
        public double NetInSpeed { get; set; }
        public double NetOutSpeed { get; set; }
        public ulong NetRx { get; set; }
        public ulong NetTx { get; set; }
        public ulong NetRxMonthly { get; set; }
        public ulong NetTxMonthly { get; set; }
        public ulong RamTotal { get; set; }
        public ulong RamUsed { get; set; }
        public ulong SwapTotal { get; set; }
        public ulong SwapUsed { get; set; }
        public ulong DiskTotal { get; set; }
        public ulong DiskUsed { get; set; }
        public ulong TcpConn { get; set; }
        public ulong UdpConn { get; set; }
        public string Region { get; set; } = "";
        public string Os { get; set; } = "";
        public string Arch { get; set; } = "";
        public string LoadAvg { get; set; } = "";
        public ulong BootTime { get; set; }
        public ulong LastUpdated { get; set; }
        public ulong ReportTimestamp { get; set; }
        public Dictionary<string, ProbeMetric> Pings { get; set; } = new();
        public Dictionary<string, ProbeMetric> Losses { get; set; } = new();

        public ulong LatestSeenMs => Math.Max(
            ProbeFormat.NormalizeTimestampMs(ReportTimestamp),
            ProbeFormat.NormalizeTimestampMs(LastUpdated));

        public static ServerRecord? FromJson(JsonElement item)
        {
            if (item.ValueKind != JsonValueKind.Object) return null;
            var id = JsonHelpers.GetString(item, "id");
            if (string.IsNullOrEmpty(id)) return null;

            var rec = new ServerRecord
            {
                Id = id,
                Name = JsonHelpers.GetString(item, "name"),
                ServerGroup = JsonHelpers.GetString(item, "server_group"),
                Tags = JsonHelpers.GetString(item, "tags"),
                ExpireDate = JsonHelpers.GetString(item, "expire_date"),
                TrafficLimit = JsonHelpers.GetString(item, "traffic_limit"),
                TrafficCalcType = JsonHelpers.GetString(item, "traffic_calc_type"),
                SortOrder = JsonHelpers.GetInt(item, "sort_order"),
                Cpu = JsonHelpers.GetDouble(item, "cpu"),
                NetInSpeed = JsonHelpers.GetDouble(item, "net_in_speed"),
                NetOutSpeed = JsonHelpers.GetDouble(item, "net_out_speed"),
                NetRx = JsonHelpers.GetUInt64(item, "net_rx"),
                NetTx = JsonHelpers.GetUInt64(item, "net_tx"),
                NetRxMonthly = JsonHelpers.GetUInt64(item, "net_rx_monthly"),
                NetTxMonthly = JsonHelpers.GetUInt64(item, "net_tx_monthly"),
                RamTotal = JsonHelpers.GetUInt64(item, "ram_total"),
                RamUsed = JsonHelpers.GetUInt64(item, "ram_used"),
                SwapTotal = JsonHelpers.GetUInt64(item, "swap_total"),
                SwapUsed = JsonHelpers.GetUInt64(item, "swap_used"),
                DiskTotal = JsonHelpers.GetUInt64(item, "disk_total"),
                DiskUsed = JsonHelpers.GetUInt64(item, "disk_used"),
                TcpConn = JsonHelpers.GetUInt64(item, "tcp_conn"),
                UdpConn = JsonHelpers.GetUInt64(item, "udp_conn"),
                Region = JsonHelpers.GetString(item, "region"),
                Os = JsonHelpers.GetString(item, "os"),
                Arch = JsonHelpers.GetString(item, "arch"),
                LoadAvg = JsonHelpers.GetString(item, "load_avg"),
                BootTime = JsonHelpers.GetUInt64(item, "boot_time"),
                LastUpdated = JsonHelpers.GetUInt64(item, "last_updated"),
                ReportTimestamp = JsonHelpers.GetUInt64(item, "report_timestamp")
            };

            foreach (var k in ProbeKeys)
            {
                rec.Pings[k] = JsonHelpers.TryGetProp(item, $"ping_{k}", out var pEl) ? ProbeMetric.Parse(pEl) : ProbeMetric.Disabled;
                rec.Losses[k] = JsonHelpers.TryGetProp(item, $"loss_{k}", out var lEl) ? ProbeMetric.Parse(lEl) : ProbeMetric.Disabled;
            }
            return rec;
        }

        public void ApplyPatch(ulong sampleTs, JsonElement data)
        {
            if (data.ValueKind != JsonValueKind.Object) return;

            if (JsonHelpers.TryGetProp(data, "cpu", out var e) && JsonHelpers.OptionalDouble(e) is { } cpu) Cpu = cpu;
            if (JsonHelpers.TryGetProp(data, "net_in_speed", out e) && JsonHelpers.OptionalDouble(e) is { } nin) NetInSpeed = nin;
            if (JsonHelpers.TryGetProp(data, "net_out_speed", out e) && JsonHelpers.OptionalDouble(e) is { } nout) NetOutSpeed = nout;
            if (JsonHelpers.TryGetProp(data, "net_rx", out e) && JsonHelpers.OptionalUInt64(e) is { } rx) NetRx = rx;
            if (JsonHelpers.TryGetProp(data, "net_tx", out e) && JsonHelpers.OptionalUInt64(e) is { } tx) NetTx = tx;
            if (JsonHelpers.TryGetProp(data, "net_rx_monthly", out e) && JsonHelpers.OptionalUInt64(e) is { } rxm) NetRxMonthly = rxm;
            if (JsonHelpers.TryGetProp(data, "net_tx_monthly", out e) && JsonHelpers.OptionalUInt64(e) is { } txm) NetTxMonthly = txm;
            if (JsonHelpers.TryGetProp(data, "ram_total", out e) && JsonHelpers.OptionalUInt64(e) is { } rt) RamTotal = rt;
            if (JsonHelpers.TryGetProp(data, "ram_used", out e) && JsonHelpers.OptionalUInt64(e) is { } ru) RamUsed = ru;
            if (JsonHelpers.TryGetProp(data, "swap_total", out e) && JsonHelpers.OptionalUInt64(e) is { } st) SwapTotal = st;
            if (JsonHelpers.TryGetProp(data, "swap_used", out e) && JsonHelpers.OptionalUInt64(e) is { } su) SwapUsed = su;
            if (JsonHelpers.TryGetProp(data, "disk_total", out e) && JsonHelpers.OptionalUInt64(e) is { } dt) DiskTotal = dt;
            if (JsonHelpers.TryGetProp(data, "disk_used", out e) && JsonHelpers.OptionalUInt64(e) is { } du) DiskUsed = du;
            if (JsonHelpers.TryGetProp(data, "tcp_conn", out e) && JsonHelpers.OptionalUInt64(e) is { } tcp) TcpConn = tcp;
            if (JsonHelpers.TryGetProp(data, "udp_conn", out e) && JsonHelpers.OptionalUInt64(e) is { } udp) UdpConn = udp;
            if (JsonHelpers.TryGetProp(data, "region", out e) && !string.IsNullOrEmpty(JsonHelpers.OptionalString(e))) Region = JsonHelpers.OptionalString(e)!;
            if (JsonHelpers.TryGetProp(data, "os", out e) && !string.IsNullOrEmpty(JsonHelpers.OptionalString(e))) Os = JsonHelpers.OptionalString(e)!;
            if (JsonHelpers.TryGetProp(data, "arch", out e) && !string.IsNullOrEmpty(JsonHelpers.OptionalString(e))) Arch = JsonHelpers.OptionalString(e)!;
            if (JsonHelpers.TryGetProp(data, "load_avg", out e) && !string.IsNullOrEmpty(JsonHelpers.OptionalString(e))) LoadAvg = JsonHelpers.OptionalString(e)!;
            if (JsonHelpers.TryGetProp(data, "boot_time", out e) && JsonHelpers.OptionalUInt64(e) is > 0 and var bt) BootTime = bt;

            foreach (var k in ProbeKeys)
            {
                if (JsonHelpers.TryGetProp(data, $"ping_{k}", out var pEl))
                    Pings[k] = ProbeMetric.Parse(pEl);
                if (JsonHelpers.TryGetProp(data, $"loss_{k}", out var lEl))
                    Losses[k] = ProbeMetric.Parse(lEl);
            }

            var payloadTs = JsonHelpers.GetUInt64Any(data, "last_updated", "report_timestamp", "timestamp");
            var ts = Math.Max(ProbeFormat.NormalizeTimestampMs(sampleTs), ProbeFormat.NormalizeTimestampMs(payloadTs));
            if (ts > LastUpdated) LastUpdated = ts;
        }
    }

    public static bool SniffServers(byte[] data)
    {
        try
        {
            using var doc = JsonDocument.Parse(data);
            return doc.RootElement.ValueKind == JsonValueKind.Object
                   && doc.RootElement.TryGetProperty("servers", out var s)
                   && s.ValueKind == JsonValueKind.Array;
        }
        catch
        {
            return false;
        }
    }

    private static Dictionary<string, string> ExtractProbeLabels(JsonElement obj)
    {
        var labels = new Dictionary<string, string>();
        (string Field, string Key)[] pairs =
        [
            ("custom_ct_name", "ct"),
            ("custom_cu_name", "cu"),
            ("custom_cm_name", "cm"),
            ("custom_bd_name", "bd"),
            ("node_1_name", "node_1"),
            ("node_2_name", "node_2"),
            ("node_3_name", "node_3"),
            ("node_4_name", "node_4")
        ];
        foreach (var (field, key) in pairs)
        {
            var v = JsonHelpers.GetString(obj, field).Trim();
            if (!string.IsNullOrEmpty(v)) labels[key] = v;
        }
        return labels;
    }

    public static SiteConfig? ParseConfig(byte[] data)
    {
        try
        {
            using var doc = JsonDocument.Parse(data);
            var root = doc.RootElement;
            if (root.ValueKind != JsonValueKind.Object) return null;
            if (!root.TryGetProperty("is_public", out var pubEl) || JsonHelpers.StrictBool(pubEl) is not { } isPub)
                return null;
            if (!root.TryGetProperty("turnstile_enabled", out var tsEl) || JsonHelpers.StrictBool(tsEl) is not { } turnstile)
                return null;

            return new SiteConfig(
                Version: JsonHelpers.GetString(root, "version").Trim(),
                SiteTitle: JsonHelpers.GetString(root, "site_title").Trim(),
                IsPublic: isPub,
                TurnstileEnabled: turnstile,
                ProbeLabels: ExtractProbeLabels(root));
        }
        catch
        {
            return null;
        }
    }

    public static (Dictionary<string, ServerRecord> Servers, Dictionary<string, string> ProbeLabels) ParseServersMap(byte[] data)
    {
        using var doc = JsonDocument.Parse(data);
        var root = doc.RootElement;
        if (root.ValueKind != JsonValueKind.Object
            || !root.TryGetProperty("servers", out var serversEl)
            || serversEl.ValueKind != JsonValueKind.Array)
        {
            throw ProbeException.Fail("解析 /api/servers 失败：响应缺少 servers 数组");
        }

        var map = new Dictionary<string, ServerRecord>(StringComparer.Ordinal);
        foreach (var item in serversEl.EnumerateArray())
        {
            var rec = ServerRecord.FromJson(item);
            if (rec is not null) map[rec.Id] = rec;
        }

        if (root.TryGetProperty("latestReportUpdates", out var updatesEl) && updatesEl.ValueKind == JsonValueKind.Array)
        {
            foreach (var upd in updatesEl.EnumerateArray())
            {
                var sid = JsonHelpers.GetString(upd, "serverId");
                if (!map.TryGetValue(sid, out var rec)) continue;
                if (!upd.TryGetProperty("samples", out var samplesEl) || samplesEl.ValueKind != JsonValueKind.Array) continue;

                var reportTs = ProbeFormat.NormalizeTimestampMs(JsonHelpers.GetUInt64(upd, "reportTs"));
                var baseTs = rec.LatestSeenMs;
                foreach (var sample in samplesEl.EnumerateArray())
                {
                    var sTs = Math.Max(ProbeFormat.NormalizeTimestampMs(JsonHelpers.GetUInt64(sample, "ts")), reportTs);
                    if (!sample.TryGetProperty("data", out var payload) || payload.ValueKind != JsonValueKind.Object) continue;
                    if (sTs == 0 || sTs >= baseTs)
                        rec.ApplyPatch(sTs, payload);
                }
            }
        }

        var labels = root.TryGetProperty("sysConfig", out var sysEl) && sysEl.ValueKind == JsonValueKind.Object
            ? ExtractProbeLabels(sysEl)
            : new Dictionary<string, string>();
        return (map, labels);
    }

    public static bool ApplyWsMessage(string text, Dictionary<string, ServerRecord> servers)
    {
        try
        {
            using var doc = JsonDocument.Parse(text);
            var root = doc.RootElement;
            if (JsonHelpers.GetString(root, "type") != "batchUpdate") return false;
            if (!root.TryGetProperty("updates", out var updatesEl) || updatesEl.ValueKind != JsonValueKind.Array) return false;

            var fallbackTs = ProbeFormat.NormalizeTimestampMs(JsonHelpers.GetUInt64(root, "ts"));
            bool changed = false;
            foreach (var upd in updatesEl.EnumerateArray())
            {
                var sid = JsonHelpers.GetString(upd, "serverId");
                if (!servers.TryGetValue(sid, out var rec)) continue;
                if (!upd.TryGetProperty("samples", out var samplesEl) || samplesEl.ValueKind != JsonValueKind.Array) continue;

                foreach (var sample in samplesEl.EnumerateArray())
                {
                    if (!sample.TryGetProperty("data", out var payload) || payload.ValueKind != JsonValueKind.Object) continue;
                    var ts = Math.Max(ProbeFormat.NormalizeTimestampMs(JsonHelpers.GetUInt64(sample, "ts")), fallbackTs);
                    rec.ApplyPatch(ts, payload);
                    changed = true;
                }
            }
            return changed;
        }
        catch
        {
            return false;
        }
    }

    public static List<string> SplitTags(string raw) =>
        (raw ?? "").Split([',', '，', ';', '；'], StringSplitOptions.RemoveEmptyEntries)
            .Select(s => s.Trim())
            .Where(s => s.Length > 0)
            .ToList();

    public static ulong ParseTrafficLimit(string raw)
    {
        var trimmed = (raw ?? "").Trim();
        if (string.IsNullOrEmpty(trimmed)) return 0;

        int idx = 0;
        while (idx < trimmed.Length && (char.IsAsciiDigit(trimmed[idx]) || trimmed[idx] == '.'))
            idx++;

        if (!double.TryParse(trimmed[..idx], NumberStyles.Float, CultureInfo.InvariantCulture, out var num)
            || !double.IsFinite(num) || num <= 0)
            return 0;

        var unit = trimmed[idx..].Trim().ToUpperInvariant();
        double mult = unit switch
        {
            _ when unit.StartsWith('P') => Math.Pow(1024, 5),
            _ when unit.StartsWith('T') => Math.Pow(1024, 4),
            _ when unit.StartsWith('G') || unit.Length == 0 => Math.Pow(1024, 3),
            _ when unit.StartsWith('M') => Math.Pow(1024, 2),
            _ when unit.StartsWith('K') => 1024.0,
            "B" => 1.0,
            _ => Math.Pow(1024, 3)
        };
        var product = num * mult;
        return product >= ulong.MaxValue ? ulong.MaxValue : (ulong)Math.Max(0, product);
    }

    public static ulong CalcTrafficUsed(string calcType, ulong rxMonthly, ulong txMonthly)
    {
        return (calcType ?? "").Trim().ToLowerInvariant() switch
        {
            "dl" or "down" or "rx" => rxMonthly,
            "ul" or "up" or "tx" => txMonthly,
            "max" => Math.Max(rxMonthly, txMonthly),
            "min" => Math.Min(rxMonthly, txMonthly),
            _ => rxMonthly > ulong.MaxValue - txMonthly ? ulong.MaxValue : rxMonthly + txMonthly
        };
    }

    public static List<NodeSnapshot> ToSnapshots(
        IReadOnlyDictionary<string, ServerRecord> servers,
        SiteConfig config,
        ulong? nowMs = null)
    {
        var now = nowMs ?? ProbeFormat.NowMs();
        return servers.Values
            .OrderBy(s => s.SortOrder)
            .ThenBy(s => s.Name, StringComparer.CurrentCultureIgnoreCase)
            .Select(s => ToSnapshot(s, config, now))
            .ToList();
    }

    public static NodeSnapshot ToSnapshot(ServerRecord s, SiteConfig? config = null, ulong? nowMs = null)
    {
        var cfg = config ?? SiteConfig.Empty;
        var now = nowMs ?? ProbeFormat.NowMs();
        var lastSeen = s.LatestSeenMs;
        bool hasMetrics = lastSeen > 0;
        bool online = hasMetrics && (now >= lastSeen ? (now - lastSeen) < OnlineThresholdMs : true);

        var bootMs = ProbeFormat.NormalizeTimestampMs(s.BootTime);
        ulong uptimeSecs = (bootMs > 0 && now >= bootMs) ? (now - bootMs) / 1000UL : 0;

        var lats = new List<double>();
        var losses = new List<double>();
        var readings = new List<ProbeReading>();

        foreach (var key in ProbeKeys)
        {
            s.Pings.TryGetValue(key, out var p);
            s.Losses.TryGetValue(key, out var l);
            switch (p.Kind)
            {
                case ProbeMetricKind.Disabled:
                    continue;
                case ProbeMetricKind.Timeout:
                    if (l.Kind != ProbeMetricKind.Disabled)
                    {
                        losses.Add(1.0);
                        readings.Add(new ProbeReading(key, cfg.LabelFor(key), null, 100));
                    }
                    break;
                case ProbeMetricKind.Value when p.NumericValue >= 0:
                    lats.Add(p.NumericValue);
                    double? lossPct = l.Kind == ProbeMetricKind.Value ? Math.Clamp(l.NumericValue, 0, 100) : null;
                    losses.Add((lossPct ?? 0) / 100.0);
                    readings.Add(new ProbeReading(key, cfg.LabelFor(key), p.NumericValue, lossPct));
                    break;
            }
        }

        double? latency = lats.Count > 0 ? lats.Average() : null;
        double? loss = losses.Count > 0 ? losses.Average() : null;

        var trimmedName = s.Name.Trim();
        var displayName = string.IsNullOrEmpty(trimmedName)
            ? $"节点 {s.Id[..Math.Min(8, s.Id.Length)]}"
            : trimmedName;
        var exp = s.ExpireDate.Trim();

        static ulong SafeMul(ulong v, ulong m) => v > ulong.MaxValue / m ? ulong.MaxValue : v * m;

        return new NodeSnapshot
        {
            Uuid = $"{UuidPrefix}{s.Id}",
            Name = displayName,
            Online = online,
            HasMetrics = hasMetrics,
            Region = s.Region.Trim(),
            Os = s.Os.Trim(),
            Arch = s.Arch.Trim(),
            Group = s.ServerGroup.Trim(),
            Tags = SplitTags(s.Tags),
            SortOrder = s.SortOrder,
            LatencyMs = latency,
            LossShare = loss,
            Probes = readings,
            CpuUsage = s.Cpu,
            RamUsed = SafeMul(s.RamUsed, MiB),
            RamTotal = SafeMul(s.RamTotal, MiB),
            SwapUsed = SafeMul(s.SwapUsed, MiB),
            SwapTotal = SafeMul(s.SwapTotal, MiB),
            DiskUsed = SafeMul(s.DiskUsed, MiB),
            DiskTotal = SafeMul(s.DiskTotal, MiB),
            NetUp = s.NetOutSpeed,
            NetDown = s.NetInSpeed,
            TotalUp = s.NetTx,
            TotalDown = s.NetRx,
            TrafficLimit = ParseTrafficLimit(s.TrafficLimit),
            TrafficUsed = CalcTrafficUsed(s.TrafficCalcType, s.NetRxMonthly, s.NetTxMonthly),
            TrafficPeriod = TrafficPeriod,
            ExpiredAt = string.IsNullOrEmpty(exp) ? null : exp,
            Tcp = s.TcpConn,
            Udp = s.UdpConn,
            UptimeSecs = uptimeSecs,
            LoadAvg = s.LoadAvg.Trim()
        };
    }

    private static Dictionary<string, string>? AuthHeaders(string credential) =>
        string.IsNullOrEmpty(credential) ? null : new Dictionary<string, string> { ["X-App-Password"] = credential };

    public static async Task<byte[]> FetchServersDataAsync(
        ProbeHttpClient client, string baseUrl, string credential, CancellationToken ct)
    {
        var (status, data) = await client.GetAsync($"{baseUrl}/api/servers", AuthHeaders(credential), ct);
        if (status == 401) throw ProbeException.Unauthorized(NeedsAppPassword);
        if (status == 403) throw ProbeException.Forbidden(NeedsTurnstileBypass);
        if (status is < 200 or >= 300)
            throw ProbeException.Fail($"请求 /api/servers 失败：HTTP {status}");
        return data;
    }

    public static async Task<SiteConfig?> FetchConfigAsync(ProbeHttpClient client, string baseUrl, CancellationToken ct)
    {
        try
        {
            var (status, data) = await client.GetAsync($"{baseUrl}/api/config", null, ct);
            return status is >= 200 and < 300 ? ParseConfig(data) : null;
        }
        catch
        {
            return null;
        }
    }

    public static async Task<PingData?> FetchHistoryAsync(
        ProbeHttpClient client,
        string baseUrl,
        string credential,
        string uuid,
        ChartRange range,
        CancellationToken ct)
    {
        if (!uuid.StartsWith(UuidPrefix, StringComparison.Ordinal)) return null;
        var rawId = uuid[UuidPrefix.Length..];
        var url = $"{baseUrl}/api/history/all?id={Uri.EscapeDataString(rawId)}&hours={range.CfsmHoursParam()}";
        try
        {
            var (status, data) = await client.GetAsync(url, AuthHeaders(credential), ct);
            if (status is < 200 or >= 300) return null;
            return ParseHistoryPing(data);
        }
        catch
        {
            return null;
        }
    }

    public static PingData ParseHistoryPing(byte[] data)
    {
        try
        {
            using var doc = JsonDocument.Parse(data);
            if (doc.RootElement.ValueKind != JsonValueKind.Array) return PingData.Empty;

            (string PingKey, string LossKey, ulong TaskId)[] specs =
            [
                ("ping_ct", "loss_ct", 1),
                ("ping_cu", "loss_cu", 2),
                ("ping_cm", "loss_cm", 3),
                ("ping_bd", "loss_bd", 4),
                ("ping_node_1", "loss_node_1", 5),
                ("ping_node_2", "loss_node_2", 6),
                ("ping_node_3", "loss_node_3", 7),
                ("ping_node_4", "loss_node_4", 8)
            ];

            var points = new List<PingPoint>();
            var ratePoints = new List<NetPoint>();
            var cpuPoints = new List<ScalarPoint>();

            foreach (var row in doc.RootElement.EnumerateArray())
            {
                if (row.ValueKind != JsonValueKind.Object) continue;
                var ts = ProbeFormat.NormalizeTimestampMs(JsonHelpers.GetUInt64(row, "timestamp"));
                if (ts == 0) continue;

                if (JsonHelpers.TryGetProp(row, "cpu", out var cpuEl) && JsonHelpers.OptionalDouble(cpuEl) is { } cpu)
                    cpuPoints.Add(new ScalarPoint(ts, Math.Clamp(cpu, 0, 100)));

                double? netIn = JsonHelpers.TryGetProp(row, "net_in_speed", out var inEl) ? JsonHelpers.OptionalDouble(inEl) : null;
                double? netOut = JsonHelpers.TryGetProp(row, "net_out_speed", out var outEl) ? JsonHelpers.OptionalDouble(outEl) : null;
                if (netIn is not null || netOut is not null)
                    ratePoints.Add(new NetPoint(ts, Math.Max(0, netOut ?? 0), Math.Max(0, netIn ?? 0), true));

                foreach (var (pk, lk, tid) in specs)
                {
                    var ping = JsonHelpers.TryGetProp(row, pk, out var pEl) ? ProbeMetric.Parse(pEl) : ProbeMetric.Disabled;
                    var loss = JsonHelpers.TryGetProp(row, lk, out var lEl) ? ProbeMetric.Parse(lEl) : ProbeMetric.Disabled;
                    switch (ping.Kind)
                    {
                        case ProbeMetricKind.Disabled:
                            continue;
                        case ProbeMetricKind.Timeout:
                            if (loss.Kind == ProbeMetricKind.Disabled) continue;
                            points.Add(new PingPoint(ts, -1, tid, 1.0));
                            break;
                        case ProbeMetricKind.Value when ping.NumericValue >= 0:
                            double share = loss.Kind == ProbeMetricKind.Value ? Math.Clamp(loss.NumericValue / 100.0, 0, 1) : 0;
                            points.Add(new PingPoint(ts, ping.NumericValue, tid, share));
                            break;
                    }
                }
            }

            points.Sort((a, b) => a.TimestampMs.CompareTo(b.TimestampMs));
            ratePoints.Sort((a, b) => a.TimestampMs.CompareTo(b.TimestampMs));
            cpuPoints.Sort((a, b) => a.TimestampMs.CompareTo(b.TimestampMs));
            return new PingData(points, PingSummarizer.Summarize(points), ratePoints, cpuPoints);
        }
        catch
        {
            return PingData.Empty;
        }
    }

    private enum WsExit { Cancelled, ReconnectWs, FallbackHttp }

    private static string SubscribePayload(IEnumerable<string> ids) =>
        JsonSerializer.Serialize(new { type = "subscribe", scope = "all", ids = ids.Take(MaxSubscribeIds).ToArray() });

    public static async Task RunSessionAsync(
        ProbeHttpClient client,
        string baseUrl,
        AppSettings settings,
        Func<MonitorSnapshot, Task> publish,
        CancellationToken ct)
    {
        var config = await FetchConfigAsync(client, baseUrl, ct) ?? SiteConfig.Empty;

        while (!ct.IsCancellationRequested)
        {
            var initialData = await FetchServersDataAsync(client, baseUrl, settings.Credential, ct);
            var (servers, sysLabels) = ParseServersMap(initialData);
            config = config.MergeLabels(sysLabels);

            await publish(new MonitorSnapshot(
                backendOk: true,
                error: null,
                provider: ProviderKind.Cfsm,
                transport: TransportMode.WebSocket,
                siteTitle: config.SiteTitle,
                nodes: ToSnapshots(servers, config)));

            var startedAt = DateTime.UtcNow;
            var exit = await RunWebSocketLoopAsync(client, baseUrl, settings, servers, config, publish, ct);
            if (ct.IsCancellationRequested || exit == WsExit.Cancelled) return;

            if (exit == WsExit.ReconnectWs && (DateTime.UtcNow - startedAt).TotalSeconds >= 30)
                continue;

            await RunHttpLoopAsync(client, baseUrl, settings, config, publish, ct);
            return;
        }
    }

    private static async Task<WsExit> RunWebSocketLoopAsync(
        ProbeHttpClient client,
        string baseUrl,
        AppSettings settings,
        Dictionary<string, ServerRecord> servers,
        SiteConfig config,
        Func<MonitorSnapshot, Task> publish,
        CancellationToken ct)
    {
        Uri wsUri;
        try { wsUri = ProbeFormat.WebSocketUri(baseUrl, "/api/ws?subscribe=all"); }
        catch { return WsExit.FallbackHttp; }

        var headers = new Dictionary<string, string> { ["Origin"] = ProbeFormat.Origin(baseUrl) };
        if (!string.IsNullOrEmpty(settings.Credential))
            headers["X-App-Password"] = settings.Credential;

        System.Net.WebSockets.ClientWebSocket ws;
        try
        {
            ws = await client.ConnectWebSocketAsync(wsUri, headers, ct);
        }
        catch
        {
            return ct.IsCancellationRequested ? WsExit.Cancelled : WsExit.FallbackHttp;
        }

        using var _ = ws;
        using var linked = CancellationTokenSource.CreateLinkedTokenSource(ct);
        var stateGate = new object();
        var lastRx = DateTime.UtcNow;
        var lastPublish = DateTime.UtcNow;
        var curConfig = config;

        try
        {
            var initialIds = servers.Keys.Take(MaxSubscribeIds).ToList();
            if (initialIds.Count > 0)
                await ProbeHttpClient.SendTextAsync(ws, SubscribePayload(initialIds), linked.Token);
        }
        catch
        {
            return ct.IsCancellationRequested ? WsExit.Cancelled : WsExit.FallbackHttp;
        }

        var statusTickSecs = Math.Clamp(settings.PollIntervalSecs, 3, 15);

        async Task<WsExit> ReaderTask()
        {
            try
            {
                while (!linked.Token.IsCancellationRequested)
                {
                    var text = await ProbeHttpClient.ReceiveTextAsync(ws, linked.Token);
                    if (text is null) return WsExit.ReconnectWs;
                    List<NodeSnapshot>? snaps = null;
                    string title;
                    lock (stateGate)
                    {
                        lastRx = DateTime.UtcNow;
                        if (ApplyWsMessage(text, servers))
                        {
                            lastPublish = DateTime.UtcNow;
                            snaps = ToSnapshots(servers, curConfig);
                        }
                        title = curConfig.SiteTitle;
                    }
                    if (snaps is not null)
                    {
                        await publish(new MonitorSnapshot(true, null, ProviderKind.Cfsm, TransportMode.WebSocket, title, snaps));
                    }
                }
                return WsExit.Cancelled;
            }
            catch
            {
                return ct.IsCancellationRequested ? WsExit.Cancelled : WsExit.ReconnectWs;
            }
        }

        async Task<WsExit> PingTask()
        {
            try
            {
                while (!linked.Token.IsCancellationRequested)
                {
                    await Task.Delay(TimeSpan.FromSeconds(25), linked.Token);
                    DateTime rx;
                    lock (stateGate) rx = lastRx;
                    if ((DateTime.UtcNow - rx).TotalSeconds >= 60)
                        return WsExit.ReconnectWs;
                    await ProbeHttpClient.SendTextAsync(ws, """{"type":"ping"}""", linked.Token);
                }
                return WsExit.Cancelled;
            }
            catch
            {
                return ct.IsCancellationRequested ? WsExit.Cancelled : WsExit.ReconnectWs;
            }
        }

        async Task<WsExit> MetadataTask()
        {
            try
            {
                while (!linked.Token.IsCancellationRequested)
                {
                    await Task.Delay(TimeSpan.FromSeconds(120), linked.Token);
                    try
                    {
                        var data = await FetchServersDataAsync(client, baseUrl, settings.Credential, linked.Token);
                        var (fresh, labels) = ParseServersMap(data);
                        List<NodeSnapshot> snaps;
                        List<string> newIds;
                        bool idsChanged;
                        string title;
                        lock (stateGate)
                        {
                            var oldKeys = new HashSet<string>(servers.Keys);
                            var merged = new Dictionary<string, ServerRecord>(StringComparer.Ordinal);
                            foreach (var (id, f) in fresh)
                            {
                                if (servers.TryGetValue(id, out var old) && old.LatestSeenMs > f.LatestSeenMs)
                                {
                                    old.Name = f.Name;
                                    old.ServerGroup = f.ServerGroup;
                                    old.Tags = f.Tags;
                                    old.ExpireDate = f.ExpireDate;
                                    old.TrafficLimit = f.TrafficLimit;
                                    old.TrafficCalcType = f.TrafficCalcType;
                                    old.SortOrder = f.SortOrder;
                                    merged[id] = old;
                                }
                                else
                                {
                                    merged[id] = f;
                                }
                            }
                            servers.Clear();
                            foreach (var (k, v) in merged) servers[k] = v;
                            idsChanged = !oldKeys.SetEquals(servers.Keys);
                            curConfig = curConfig.MergeLabels(labels);
                            lastPublish = DateTime.UtcNow;
                            snaps = ToSnapshots(servers, curConfig);
                            newIds = servers.Keys.Take(MaxSubscribeIds).ToList();
                            title = curConfig.SiteTitle;
                        }
                        if (idsChanged && newIds.Count > 0)
                            await ProbeHttpClient.SendTextAsync(ws, SubscribePayload(newIds), linked.Token);
                        await publish(new MonitorSnapshot(true, null, ProviderKind.Cfsm, TransportMode.WebSocket, title, snaps));
                    }
                    catch when (!linked.Token.IsCancellationRequested) { }
                }
                return WsExit.Cancelled;
            }
            catch
            {
                return WsExit.Cancelled;
            }
        }

        async Task<WsExit> LivenessTask()
        {
            try
            {
                while (!linked.Token.IsCancellationRequested)
                {
                    await Task.Delay(TimeSpan.FromSeconds(statusTickSecs), linked.Token);
                    List<NodeSnapshot>? snaps = null;
                    string title;
                    lock (stateGate)
                    {
                        title = curConfig.SiteTitle;
                        if ((DateTime.UtcNow - lastPublish).TotalSeconds >= statusTickSecs)
                        {
                            lastPublish = DateTime.UtcNow;
                            snaps = ToSnapshots(servers, curConfig);
                        }
                    }
                    if (snaps is not null)
                        await publish(new MonitorSnapshot(true, null, ProviderKind.Cfsm, TransportMode.WebSocket, title, snaps));
                }
                return WsExit.Cancelled;
            }
            catch
            {
                return WsExit.Cancelled;
            }
        }

        var tasks = new[] { ReaderTask(), PingTask(), MetadataTask(), LivenessTask() };
        var completed = await Task.WhenAny(tasks);
        linked.Cancel();
        try { await Task.WhenAll(tasks); } catch { }
        return await completed;
    }

    private static async Task RunHttpLoopAsync(
        ProbeHttpClient client,
        string baseUrl,
        AppSettings settings,
        SiteConfig config,
        Func<MonitorSnapshot, Task> publish,
        CancellationToken ct)
    {
        var cfg = config;
        var interval = Math.Max(settings.PollIntervalSecs, 1);
        while (!ct.IsCancellationRequested)
        {
            var data = await FetchServersDataAsync(client, baseUrl, settings.Credential, ct);
            var (servers, labels) = ParseServersMap(data);
            cfg = cfg.MergeLabels(labels);
            await publish(new MonitorSnapshot(true, null, ProviderKind.Cfsm, TransportMode.Http, cfg.SiteTitle, ToSnapshots(servers, cfg)));
            await Task.Delay(TimeSpan.FromSeconds(interval), ct);
        }
    }
}
