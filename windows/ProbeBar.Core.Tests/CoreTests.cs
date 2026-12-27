using System.Text;
using ProbeBar.Core;
using ProbeBar.Core.Providers;
using Xunit;

namespace ProbeBar.Core.Tests;

public sealed class CoreTests
{
    [Fact]
    public void OriginAndUrlNormalization()
    {
        Assert.Equal("https://status.example.com", ProbeFormat.NormalizeBaseUrl("status.example.com/"));
        Assert.Equal("https://status.example.com", ProbeFormat.Origin("https://status.example.com:443/sub"));
        Assert.Equal("http://10.0.0.5:8080", ProbeFormat.Origin("http://10.0.0.5:8080/panel"));
        Assert.Equal(
            "wss://status.example.com/api/ws?subscribe=all",
            ProbeFormat.WebSocketUri("https://status.example.com", "/api/ws?subscribe=all").ToString());
    }

    [Fact]
    public void BackendSniffing()
    {
        Assert.True(CFSMProvider.SniffServers("""{"servers":[]}"""u8.ToArray()));
        Assert.False(CFSMProvider.SniffServers("""{"nodes":[]}"""u8.ToArray()));
        Assert.Equal(ProviderKind.Monitor, ProviderRouter.SniffNodesEndpoint("""{"nodes":[{"id":1}]}"""u8.ToArray()));
        Assert.Equal(ProviderKind.Komari, ProviderRouter.SniffNodesEndpoint("""{"status":"success","data":[]}"""u8.ToArray()));
    }

    [Fact]
    public void CfsmServersParsingAndLatestReportUpdates()
    {
        ulong nowMs = 1_700_000_000_000UL;
        var json = $$"""
        {
          "servers": [
            {
              "id": "tokyo-1",
              "name": "Tokyo Edge",
              "server_group": "JP",
              "tags": "CN2, BGP；精品",
              "traffic_limit": "1TB",
              "traffic_calc_type": "sum",
              "sort_order": 1,
              "cpu": 12.5,
              "net_in_speed": 1024,
              "net_out_speed": 2048,
              "ram_total": 4096,
              "ram_used": 1024,
              "disk_total": 51200,
              "disk_used": 10240,
              "net_rx_monthly": 1000,
              "net_tx_monthly": 500,
              "ping_ct": 35.2,
              "loss_ct": 0,
              "ping_cu": false,
              "loss_cu": false,
              "ping_cm": null,
              "loss_cm": 100,
              "last_updated": {{nowMs - 60_000}}
            }
          ],
          "latestReportUpdates": [
            {
              "serverId": "tokyo-1",
              "reportTs": {{nowMs - 5_000}},
              "samples": [
                {
                  "ts": {{nowMs - 5_000}},
                  "data": { "cpu": 42.0, "net_in_speed": 8192 }
                }
              ]
            }
          ],
          "sysConfig": { "custom_ct_name": "上海电信" }
        }
        """;

        var (map, labels) = CFSMProvider.ParseServersMap(Encoding.UTF8.GetBytes(json));
        var cfg = CFSMProvider.SiteConfig.Empty.MergeLabels(labels);
        var snaps = CFSMProvider.ToSnapshots(map, cfg, nowMs);

        Assert.Single(snaps);
        var s = snaps[0];
        Assert.Equal("cf:tokyo-1", s.Uuid);
        Assert.True(s.Online);
        Assert.Equal(42.0, s.CpuUsage);
        Assert.Equal(8192, s.NetDown);
        Assert.Equal(4096UL * 1024 * 1024, s.RamTotal);
        Assert.Equal(1500UL, s.TrafficUsed);
        Assert.Equal(1024UL * 1024 * 1024 * 1024, s.TrafficLimit);
        Assert.Equal(new[] { "CN2", "BGP", "精品" }, s.Tags);
        Assert.Equal(2, s.Probes.Count);
        Assert.Equal("上海电信", s.Probes[0].Label);
        Assert.Equal(35.2, s.Probes[0].LatencyMs);
        Assert.Null(s.Probes[1].LatencyMs);
        Assert.Equal(100, s.Probes[1].LossPct);
    }

    [Fact]
    public void CfsmWebSocketBatchUpdateMergesIncrementally()
    {
        ulong baseTs = 1_700_000_000_000UL;
        var servers = new Dictionary<string, CFSMProvider.ServerRecord>
        {
            ["s1"] = new() { Id = "s1", Name = "HK", Cpu = 10, LastUpdated = baseTs }
        };
        var wsFrame = $$"""
        {
          "type": "batchUpdate",
          "ts": {{baseTs + 3000}},
          "updates": [
            {
              "serverId": "s1",
              "samples": [
                { "ts": {{baseTs + 3000}}, "data": { "cpu": 77.5, "net_out_speed": 9999 } }
              ]
            }
          ]
        }
        """;

        Assert.True(CFSMProvider.ApplyWsMessage(wsFrame, servers));
        Assert.Equal(77.5, servers["s1"].Cpu);
        Assert.Equal(9999, servers["s1"].NetOutSpeed);
        Assert.Equal(baseTs + 3000, servers["s1"].LastUpdated);
    }

    [Fact]
    public void CfsmHistoryPingDistinguishesDisabledVsTimeoutAndExtractsRateCpu()
    {
        var json = """
        [
          {"timestamp": 1700000000, "cpu": 25.5, "net_in_speed": 5000, "net_out_speed": 2000, "ping_ct": 30, "loss_ct": 0, "ping_cu": false, "loss_cu": false, "ping_cm": null, "loss_cm": 100},
          {"timestamp": 1700000060, "cpu": 35.0, "net_in_speed": 8000, "net_out_speed": 3000, "ping_ct": 40, "loss_ct": 10, "ping_cu": false, "loss_cu": false}
        ]
        """;
        var parsed = CFSMProvider.ParseHistoryPing(Encoding.UTF8.GetBytes(json));
        Assert.Equal(3, parsed.Points.Count);
        Assert.Equal(2, parsed.RatePoints.Count);
        Assert.Equal(2, parsed.CpuPoints.Count);
        Assert.Equal(40, parsed.Summary.LatencyMs);
        Assert.NotNull(parsed.Summary.LossShare);
        Assert.True(parsed.Summary.LossShare > 0.3);
    }

    [Fact]
    public void TrafficLimitVariants()
    {
        Assert.Equal(1024UL * 1024 * 1024, CFSMProvider.ParseTrafficLimit("1GB"));
        Assert.Equal(500UL * 1024 * 1024 * 1024, CFSMProvider.ParseTrafficLimit("500G"));
        Assert.Equal(2UL * 1024 * 1024 * 1024 * 1024, CFSMProvider.ParseTrafficLimit("2 TB"));
        Assert.Equal(0UL, CFSMProvider.ParseTrafficLimit(""));
    }

    [Fact]
    public void HistoryBufferMergesBackendHistoryAndLiveFrames()
    {
        ulong now = 1_700_000_000_000UL;
        var buf = new NetHistoryBuffer();
        buf.Push(new NetFrame(now - 2_000, new Dictionary<string, NodeFrameSample>
        {
            ["a"] = new(Up: 100, Down: 200, Cpu: 50, LatencyMs: 25, LossPct: 1.0)
        }));

        var hist = new Dictionary<string, PingData>
        {
            ["a"] = new(
                [new PingPoint(now - 120_000, 30, 1, 0.0)],
                new PingSummary(30, 0),
                [new NetPoint(now - 120_000, 50, 150)],
                [new ScalarPoint(now - 120_000, 20)])
        };

        var rates = buf.AggregateSeries((int)ChartRange.FiveMinutes, hist, now);
        Assert.Equal(2, rates.Count);
        var cpus = buf.AggregateCpuSeries((int)ChartRange.FiveMinutes, hist, now);
        Assert.Equal(2, cpus.Count);
        var lats = buf.AggregateLatencySeries((int)ChartRange.FiveMinutes, hist, now);
        Assert.Equal(2, lats.Count);
    }

    [Fact]
    public void SettingsStoreRoundTripAndHeightClamp()
    {
        var tmp = Path.Combine(Path.GetTempPath(), $"probebar-test-{Guid.NewGuid():N}.json");
        try
        {
            var store = new SettingsStore(tmp);
            var s = new AppSettings
            {
                BackendUrl = "  https://status.example.com///  ",
                Credential = "  my-secret  ",
                PopoverHeight = 2000,
                ChartRange = ChartRange.TwelveHours,
                AggregateChartMetric = ChartMetric.Latency,
                HiddenNodes = [" a ", "a", ""]
            };
            store.Save(s);
            var loaded = store.Load();
            Assert.Equal("https://status.example.com", loaded.BackendUrl);
            Assert.Equal("my-secret", loaded.Credential);
            Assert.Equal(PopoverHeightBounds.HardMaxHeight, loaded.PopoverHeight);
            Assert.Equal(ChartRange.TwelveHours, loaded.ChartRange);
            Assert.Equal(ChartMetric.Latency, loaded.AggregateChartMetric);
            Assert.Equal(new[] { "a" }, loaded.HiddenNodes);
        }
        finally
        {
            if (File.Exists(tmp)) File.Delete(tmp);
        }
    }
}
