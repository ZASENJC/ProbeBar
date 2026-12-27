using System.Text.Json;

namespace ProbeBar.Core.Providers;

public sealed record NodeOption(string Uuid, string Name, IReadOnlyList<string> Tags);

public sealed record ConnectionTestResult(
    ProviderKind Provider,
    string Version,
    string SiteTitle,
    List<NodeOption> Nodes)
{
    public string SummaryMessage
    {
        get
        {
            var parts = new[] { SiteTitle, Version }.Where(s => !string.IsNullOrWhiteSpace(s)).ToArray();
            var meta = string.Join(" · ", parts);
            return string.IsNullOrEmpty(meta)
                ? $"连接成功（{Provider.Label()}），发现 {Nodes.Count} 个节点"
                : $"连接成功（{Provider.Label()} · {meta}），发现 {Nodes.Count} 个节点";
        }
    }
}

public static class ProviderRouter
{
    public const string UnauthorizedUnknown =
        "后端返回 401：CF-Server-Monitor 私有站请填 App 访问口令；Komari 私有站请填 API Key；极简探针需开启公开页";

    public static ProviderKind? SniffNodesEndpoint(byte[] data)
    {
        try
        {
            using var doc = JsonDocument.Parse(data);
            var root = doc.RootElement;
            if (root.ValueKind != JsonValueKind.Object) return null;
            if (root.TryGetProperty("nodes", out var n) && n.ValueKind == JsonValueKind.Array)
                return ProviderKind.Monitor;
            if (root.TryGetProperty("status", out var s) && s.ValueKind == JsonValueKind.String
                && root.TryGetProperty("data", out _))
                return ProviderKind.Komari;
            return null;
        }
        catch
        {
            return null;
        }
    }

    public static async Task<ProviderKind> ResolveProviderAsync(
        ProbeHttpClient client, AppSettings settings, string baseUrl, CancellationToken ct)
    {
        switch (settings.BackendKind)
        {
            case BackendKind.Cfsm: return ProviderKind.Cfsm;
            case BackendKind.Komari: return ProviderKind.Komari;
            case BackendKind.Monitor: return ProviderKind.Monitor;
            case BackendKind.Auto:
            default:
                ProbeException? cfsmError = null;
                try
                {
                    var data = await CFSMProvider.FetchServersDataAsync(client, baseUrl, settings.Credential, ct);
                    if (CFSMProvider.SniffServers(data))
                        return ProviderKind.Cfsm;
                }
                catch (ProbeException ex)
                {
                    if (ex.Kind is ProbeErrorKind.Unauthorized or ProbeErrorKind.Forbidden
                        && await CFSMProvider.FetchConfigAsync(client, baseUrl, ct) is not null)
                    {
                        throw;
                    }
                    cfsmError = ex;
                }
                catch { }

                try
                {
                    var headers = string.IsNullOrEmpty(settings.Credential)
                        ? null
                        : new Dictionary<string, string> { ["Authorization"] = $"Bearer {settings.Credential}" };
                    var (status, data) = await client.GetAsync($"{baseUrl}/api/nodes", headers, ct);
                    if (status == 401) throw ProbeException.Unauthorized(UnauthorizedUnknown);
                    if (status is >= 200 and < 300 && SniffNodesEndpoint(data) is { } detected)
                        return detected;
                }
                catch (ProbeException)
                {
                    throw;
                }
                catch { }

                if (cfsmError is not null) throw cfsmError;
                throw ProbeException.Fail("无法识别后端类型：未匹配 CF-Server-Monitor（/api/servers）、Komari 或极简探针（/api/nodes）");
        }
    }

    public static async Task<ConnectionTestResult> TestConnectionAsync(AppSettings settings, CancellationToken ct = default)
    {
        var s = settings.Sanitized();
        var baseUrl = ProbeFormat.NormalizeBaseUrl(s.BackendUrl);
        using var client = new ProbeHttpClient(s.CustomUserAgent, s.AcceptInvalidCerts, timeoutSecs: 8);
        var provider = await ResolveProviderAsync(client, s, baseUrl, ct);

        switch (provider)
        {
            case ProviderKind.Cfsm:
            {
                var data = await CFSMProvider.FetchServersDataAsync(client, baseUrl, s.Credential, ct);
                if (!CFSMProvider.SniffServers(data))
                    throw ProbeException.Fail("响应不是 CF-Server-Monitor 的 /api/servers 格式");
                var (map, _) = CFSMProvider.ParseServersMap(data);
                var cfg = await CFSMProvider.FetchConfigAsync(client, baseUrl, ct) ?? CFSMProvider.SiteConfig.Empty;
                var nodes = CFSMProvider.ToSnapshots(map, cfg)
                    .Select(n => new NodeOption(n.Uuid, n.Name, n.Tags))
                    .ToList();
                return new ConnectionTestResult(ProviderKind.Cfsm, cfg.Version, cfg.SiteTitle, nodes);
            }
            case ProviderKind.Komari:
            {
                var map = await KomariProvider.FetchNodesAsync(client, baseUrl, s.Credential, ct);
                var ver = await KomariProvider.FetchVersionAsync(client, baseUrl, ct);
                var nodes = map.Values
                    .Select(c => new NodeOption(c.Uuid, c.Name, c.Tags))
                    .OrderBy(n => n.Name, StringComparer.CurrentCultureIgnoreCase)
                    .ToList();
                return new ConnectionTestResult(ProviderKind.Komari, ver, "", nodes);
            }
            case ProviderKind.Monitor:
            default:
            {
                var (status, data) = await client.GetAsync($"{baseUrl}/api/nodes", null, ct);
                if (status == 401) throw ProbeException.Unauthorized(MonitorProvider.NeedsPublicPage);
                if (status is < 200 or >= 300) throw ProbeException.Fail($"请求 /api/nodes 失败：HTTP {status}");
                var snaps = MonitorProvider.ParseFrame(data);
                var site = await MonitorProvider.FetchSiteNameAsync(client, baseUrl, ct);
                var nodes = snaps.Select(n => new NodeOption(n.Uuid, n.Name, n.Tags)).ToList();
                return new ConnectionTestResult(ProviderKind.Monitor, "", site, nodes);
            }
        }
    }

    public static Task<PingData?> FetchHistoryAsync(
        ProviderKind provider,
        ProbeHttpClient client,
        string baseUrl,
        string credential,
        string uuid,
        ChartRange range,
        CancellationToken ct) => provider switch
    {
        ProviderKind.Cfsm => CFSMProvider.FetchHistoryAsync(client, baseUrl, credential, uuid, range, ct),
        ProviderKind.Komari => KomariProvider.FetchPingAsync(client, baseUrl, credential, uuid, range.WholeHours(), ct),
        ProviderKind.Monitor => MonitorProvider.FetchPingAsync(client, baseUrl, uuid, range.WholeHours(), ct),
        _ => Task.FromResult<PingData?>(null)
    };

    public static Task RunSessionAsync(
        ProviderKind provider,
        ProbeHttpClient client,
        string baseUrl,
        AppSettings settings,
        Func<MonitorSnapshot, Task> publish,
        CancellationToken ct) => provider switch
    {
        ProviderKind.Cfsm => CFSMProvider.RunSessionAsync(client, baseUrl, settings, publish, ct),
        ProviderKind.Komari => KomariProvider.RunSessionAsync(client, baseUrl, settings, publish, ct),
        ProviderKind.Monitor => MonitorProvider.RunSessionAsync(client, baseUrl, settings, publish, ct),
        _ => Task.CompletedTask
    };
}
