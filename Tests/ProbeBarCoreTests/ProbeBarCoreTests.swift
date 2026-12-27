import Foundation
import XCTest
@testable import ProbeBarCore

final class ProbeBarCoreTests: XCTestCase {

    // MARK: - CF-Server-Monitor Parsing & Billing

    func testCFSMServersParsingUnitsBillingAndLatestUpdates() throws {
        let now: UInt64 = 1_780_000_000_000
        let recent = now - 15_000
        let stale = now - 600_000
        let boot = now - 86_400_000

        let json = """
        {
          "servers": [
            {
              "id": "9b2c4d3e-1a2b-4c5d-9e8f-7a6b5c4d3e2f",
              "name": "HK-01",
              "server_group": "香港",
              "tags": "hk, cn2 , bgp",
              "expire_date": "2027-06-30",
              "traffic_limit": "1TB",
              "traffic_calc_type": "total",
              "sort_order": 0,
              "cpu": 12.5,
              "ram_total": 8192,
              "ram_used": 4096,
              "swap_total": 2048,
              "swap_used": 256,
              "disk_total": 102400,
              "disk_used": 51200,
              "net_in_speed": 2048,
              "net_out_speed": 1024,
              "net_rx": 5000000,
              "net_tx": 3000000,
              "net_rx_monthly": 1073741824,
              "net_tx_monthly": 536870912,
              "tcp_conn": 42,
              "udp_conn": 7,
              "region": "HK",
              "os": "Ubuntu 24.04",
              "arch": "x86_64",
              "load_avg": "0.10 0.20 0.30",
              "boot_time": "\(boot)",
              "last_updated": \(recent),
              "timestamp": 1700000000000,
              "ping_ct": 20,
              "ping_cu": 30,
              "ping_cm": false,
              "ping_bd": null,
              "loss_ct": 0,
              "loss_cu": 10,
              "loss_cm": false,
              "loss_bd": 100
            },
            {
              "id": "offline-1",
              "name": "JP-Old",
              "server_group": "日本",
              "traffic_limit": "500GB",
              "traffic_calc_type": "ul",
              "sort_order": 1,
              "net_rx_monthly": 1000,
              "net_tx_monthly": 400,
              "last_updated": \(stale),
              "timestamp": \(now)
            },
            {
              "id": "fresh-2",
              "name": "  ",
              "sort_order": 2,
              "last_updated": 0,
              "timestamp": \(now)
            }
          ],
          "latestReportUpdates": [
            {
              "serverId": "9b2c4d3e-1a2b-4c5d-9e8f-7a6b5c4d3e2f",
              "reportTs": \(now),
              "samples": [
                {
                  "ts": \(now),
                  "data": {
                    "cpu": 25.0,
                    "net_in_speed": 4096,
                    "net_out_speed": 2048
                  }
                }
              ]
            }
          ],
          "sysConfig": {
            "custom_ct_name": "广州电信"
          }
        }
        """

        let (map, labels) = try CFSMProvider.parseServersMap(Data(json.utf8))
        let cfg = CFSMProvider.SiteConfig(
            version: "2.8.0",
            siteTitle: "My Status",
            isPublic: true,
            turnstileEnabled: false,
            probeLabels: labels
        )
        let snaps = CFSMProvider.toSnapshots(map, config: cfg, nowMs: now)
        XCTAssertEqual(snaps.count, 3)

        let hk = snaps[0]
        XCTAssertEqual(hk.uuid, "cf:9b2c4d3e-1a2b-4c5d-9e8f-7a6b5c4d3e2f")
        XCTAssertEqual(hk.name, "HK-01")
        XCTAssertTrue(hk.online)
        XCTAssertTrue(hk.hasMetrics)
        XCTAssertEqual(hk.group, "香港")
        XCTAssertEqual(hk.tags, ["hk", "cn2", "bgp"])
        XCTAssertEqual(hk.expiredAt, "2027-06-30")
        XCTAssertEqual(hk.cpuUsage, 25.0, accuracy: 1e-9)
        XCTAssertEqual(hk.netDown, 4096.0, accuracy: 1e-9)
        XCTAssertEqual(hk.netUp, 2048.0, accuracy: 1e-9)
        XCTAssertEqual(hk.ramTotal, 8192 * CFSMProvider.mib)
        XCTAssertEqual(hk.ramUsed, 4096 * CFSMProvider.mib)
        XCTAssertEqual(hk.diskTotal, 102_400 * CFSMProvider.mib)
        XCTAssertEqual(hk.trafficLimit, UInt64(pow(1024.0, 4)))
        XCTAssertEqual(hk.trafficUsed, 1_073_741_824 + 536_870_912)
        XCTAssertEqual(hk.trafficPeriod, "本月")
        XCTAssertEqual(hk.uptimeSecs, 86_400)
        XCTAssertEqual(hk.latencyMs ?? -1, 25.0, accuracy: 1e-9)
        XCTAssertEqual(hk.lossShare ?? -1, 1.1 / 3.0, accuracy: 1e-9)
        XCTAssertEqual(hk.probes.first?.label, "广州电信")

        let jp = snaps[1]
        XCTAssertFalse(jp.online)
        XCTAssertTrue(jp.hasMetrics)
        XCTAssertEqual(jp.trafficUsed, 400)

        let fresh = snaps[2]
        XCTAssertFalse(fresh.online)
        XCTAssertFalse(fresh.hasMetrics)
        XCTAssertEqual(fresh.name, "节点 fresh-2")
    }

    func testCFSMWebSocketBatchUpdateMergesIncrementally() throws {
        let now: UInt64 = 1_780_000_000_000
        let initial = """
        {"servers":[{"id":"s1","name":"A","cpu":10,"disk_total":102400,"last_updated":\(now)}]}
        """
        var (map, _) = try CFSMProvider.parseServersMap(Data(initial.utf8))
        let msg = """
        {"type":"batchUpdate","ts":\(now + 2000),"updates":[{"serverId":"s1","samples":[{"ts":\(now + 2000),"data":{"cpu":"66.5","net_out_speed":"9999"}}]}]}
        """
        XCTAssertTrue(CFSMProvider.applyWSMessage(msg, onto: &map))
        XCTAssertEqual(map["s1"]?.cpu ?? 0, 66.5, accuracy: 1e-9)
        XCTAssertEqual(map["s1"]?.netOutSpeed ?? 0, 9999.0, accuracy: 1e-9)
        XCTAssertEqual(map["s1"]?.diskTotal, 102_400)
        XCTAssertEqual(map["s1"]?.lastUpdated, now + 2000)
    }

    func testCFSMHistoryPingDisabledVsTimeout() {
        let body = """
        [
          {
            "timestamp": 1780000000000,
            "cpu": 18.5,
            "net_in_speed": 2048,
            "net_out_speed": 1024,
            "ping_ct": 20, "loss_ct": 0,
            "ping_cu": null, "loss_cu": 100,
            "ping_cm": false, "loss_cm": false,
            "ping_bd": null, "loss_bd": false
          },
          {
            "timestamp": 1780000060000,
            "cpu": 24.0,
            "net_in_speed": 4096,
            "net_out_speed": 512,
            "ping_ct": 30, "loss_ct": 25,
            "ping_cu": 40, "loss_cu": 0
          }
        ]
        """
        let ping = CFSMProvider.parseHistoryPing(Data(body.utf8))
        XCTAssertEqual(ping.points.count, 4)
        XCTAssertEqual(ping.cpuPoints.count, 2)
        XCTAssertEqual(ping.cpuPoints[0].value, 18.5, accuracy: 1e-6)
        XCTAssertEqual(ping.ratePoints.count, 2)
        XCTAssertEqual(ping.ratePoints[1].down, 4096.0, accuracy: 1e-6)
        XCTAssertEqual(ping.ratePoints[1].up, 512.0, accuracy: 1e-6)
        let timeout = ping.points.first { $0.taskId == 2 && $0.latencyMs < 0 }
        XCTAssertNotNil(timeout)
        XCTAssertEqual(timeout?.lossShare, 1.0)
        XCTAssertEqual(ping.summary.latencyMs ?? -1, 35.0, accuracy: 1e-9)
        XCTAssertEqual(ping.summary.lossShare ?? -1, 0.3125, accuracy: 1e-9)
    }

    func testChartRange12hAndBackendHistoryMerge() {
        XCTAssertEqual(ChartRange.fiveMinutes.cfsmHoursParam, "0.167")
        XCTAssertEqual(ChartRange.fifteenMinutes.cfsmHoursParam, "0.5")
        XCTAssertEqual(ChartRange.oneHour.cfsmHoursParam, "1")
        XCTAssertEqual(ChartRange.sixHours.cfsmHoursParam, "6")
        XCTAssertEqual(ChartRange.twelveHours.cfsmHoursParam, "12")

        let baseMs: UInt64 = 1_780_000_000_000
        let h1 = PingData(
            points: [],
            summary: .empty,
            ratePoints: [
                NetPoint(timestampMs: baseMs, up: 100, down: 200),
                NetPoint(timestampMs: baseMs + 600_000, up: 300, down: 400),
            ],
            cpuPoints: [
                ScalarPoint(timestampMs: baseMs, value: 20),
                ScalarPoint(timestampMs: baseMs + 600_000, value: 40),
            ]
        )
        let h2 = PingData(
            points: [],
            summary: .empty,
            ratePoints: [
                NetPoint(timestampMs: baseMs + 5000, up: 50, down: 100),
                NetPoint(timestampMs: baseMs + 605_000, up: 150, down: 200),
            ],
            cpuPoints: [
                ScalarPoint(timestampMs: baseMs + 5000, value: 40),
                ScalarPoint(timestampMs: baseMs + 605_000, value: 60),
            ]
        )

        var buf = NetHistoryBuffer()
        buf.push(NetFrame(
            timestampMs: baseMs + 1_200_000,
            nodes: [
                "n1": NodeFrameSample(up: 500, down: 600, cpu: 30),
                "n2": NodeFrameSample(up: 100, down: 200, cpu: 50),
            ]
        ))

        let aggRates = buf.aggregateSeries(
            rangeSecs: ChartRange.twelveHours.rawValue,
            backendHistory: ["n1": h1, "n2": h2],
            nowMs: baseMs + 1_300_000
        )
        XCTAssertEqual(aggRates.count, 3)
        // First bucket sums n1(100/200) + n2(50/100) = 150/300
        XCTAssertEqual(aggRates[0].up, 150.0, accuracy: 1e-6)
        XCTAssertEqual(aggRates[0].down, 300.0, accuracy: 1e-6)
        // Live frame sums 500+100=600, 600+200=800
        XCTAssertEqual(aggRates[2].up, 600.0, accuracy: 1e-6)
        XCTAssertEqual(aggRates[2].down, 800.0, accuracy: 1e-6)

        let aggCPU = buf.aggregateCPUSeries(
            rangeSecs: ChartRange.twelveHours.rawValue,
            backendHistory: ["n1": h1, "n2": h2],
            nowMs: baseMs + 1_300_000
        )
        XCTAssertEqual(aggCPU.count, 3)
        XCTAssertEqual(aggCPU[0].value, 30.0, accuracy: 1e-6)
        XCTAssertEqual(aggCPU[2].value, 40.0, accuracy: 1e-6)
    }

    func testTrafficLimitVariants() {
        XCTAssertEqual(CFSMProvider.parseTrafficLimit("1TB"), UInt64(pow(1024.0, 4)))
        XCTAssertEqual(CFSMProvider.parseTrafficLimit("500GB"), 500 * UInt64(pow(1024.0, 3)))
        XCTAssertEqual(CFSMProvider.parseTrafficLimit("500"), 500 * UInt64(pow(1024.0, 3)))
        XCTAssertEqual(CFSMProvider.parseTrafficLimit("2048MB"), 2048 * CFSMProvider.mib)
        XCTAssertEqual(CFSMProvider.parseTrafficLimit(""), 0)
        XCTAssertEqual(CFSMProvider.parseTrafficLimit("0"), 0)
    }

    // MARK: - Sniffing & URL Helpers

    func testBackendSniffing() {
        XCTAssertTrue(CFSMProvider.sniffServers(Data(#"{"servers":[]}"#.utf8)))
        XCTAssertFalse(CFSMProvider.sniffServers(Data(#"{"nodes":[]}"#.utf8)))
        XCTAssertNotNil(CFSMProvider.parseConfig(Data(#"{"is_public":true,"turnstile_enabled":false,"version":"2.8.0"}"#.utf8)))
        XCTAssertNil(CFSMProvider.parseConfig(Data(#"{"status":"ok"}"#.utf8)))
        XCTAssertEqual(ProviderRouter.sniffNodesEndpoint(Data(#"{"status":"success","data":[]}"#.utf8)), .komari)
        XCTAssertEqual(ProviderRouter.sniffNodesEndpoint(Data(#"{"admin":false,"nodes":[]}"#.utf8)), .monitor)
        XCTAssertNil(ProviderRouter.sniffNodesEndpoint(Data("<html>404</html>".utf8)))
    }

    func testOriginAndURLNormalization() throws {
        XCTAssertEqual(try ProbeFormat.normalizeBaseURL(" https://status.example.com/ "), "https://status.example.com")
        XCTAssertEqual(try ProbeFormat.normalizeBaseURL("status.example.com"), "https://status.example.com")
        XCTAssertEqual(ProbeFormat.origin(of: "https://status.example.com"), "https://status.example.com")
        XCTAssertEqual(ProbeFormat.origin(of: "https://status.example.com:443"), "https://status.example.com")
        XCTAssertEqual(ProbeFormat.origin(of: "https://status.example.com:8443/sub"), "https://status.example.com:8443")
        XCTAssertEqual(ProbeFormat.flagEmoji(for: "HK"), "🇭🇰")
        XCTAssertEqual(ProbeFormat.flagEmoji(for: "US"), "🇺🇸")
        XCTAssertEqual(ProbeFormat.menuBarRate(512), "512 B/s")
        XCTAssertEqual(ProbeFormat.menuBarRate(2048), "2 KB/s")
        XCTAssertEqual(ProbeFormat.menuBarRate(3.4 * 1024 * 1024), "3.4 MB/s")
    }

    // MARK: - History Buffer & Settings Store

    func testNetHistoryRetentionAndDownsampling() {
        var hist = NetHistoryBuffer()
        for i in 0..<250 as Range<UInt64> {
            hist.push(NetFrame(
                timestampMs: i * 1000,
                nodes: ["a": NodeFrameSample(up: Double(i), down: Double(i * 2), cpu: 25.0, latencyMs: 30.0, lossPct: 1.5)]
            ))
        }
        // Reject backwards timestamps
        hist.push(NetFrame(
            timestampMs: 1000,
            nodes: ["a": NodeFrameSample(up: 9999, down: 9999, cpu: 99)]
        ))
        let series = hist.aggregateSeries(rangeSecs: 300, nowMs: 250_000, maxPoints: 100)
        XCTAssertLessThanOrEqual(series.count, 100)
        XCTAssertFalse(series.isEmpty)

        let aggCPU = hist.aggregateCPUSeries(rangeSecs: 300, nowMs: 250_000, maxPoints: 100)
        XCTAssertFalse(aggCPU.isEmpty)
        XCTAssertEqual(aggCPU.last?.value ?? -1, 25.0, accuracy: 1e-6)

        let nodeCPU = hist.nodeCPUSeries(uuid: "a", rangeSecs: 300, nowMs: 250_000, maxPoints: 100)
        XCTAssertEqual(nodeCPU.last?.value ?? -1, 25.0, accuracy: 1e-6)
    }

    func testLatencyAndLossSeriesMergeHistoryAndLiveFrames() {
        var hist = NetHistoryBuffer()
        let baseMs: UInt64 = 1_780_000_000_000
        // Historical ping points at minute 0 and minute 1 (two probes each)
        let pingData = PingData(
            points: [
                PingPoint(timestampMs: baseMs, latencyMs: 20, taskId: 1, lossShare: 0.0),
                PingPoint(timestampMs: baseMs + 1000, latencyMs: 40, taskId: 2, lossShare: 0.1),
                PingPoint(timestampMs: baseMs + 60_000, latencyMs: 50, taskId: 1, lossShare: 0.0),
                PingPoint(timestampMs: baseMs + 60_000, latencyMs: -1, taskId: 2, lossShare: 1.0),
            ],
            summary: PingSummary(latencyMs: 50, lossShare: 0.275)
        )
        // Newer live frame at minute 2
        hist.push(NetFrame(
            timestampMs: baseMs + 120_000,
            nodes: ["n1": NodeFrameSample(up: 0, down: 0, cpu: 10, latencyMs: 60, lossPct: 2.0)]
        ))

        let latSeries = hist.nodeLatencySeries(uuid: "n1", rangeSecs: 600, pingData: pingData, nowMs: baseMs + 130_000)
        XCTAssertEqual(latSeries.count, 3)
        XCTAssertEqual(latSeries[0].value, 30.0, accuracy: 1e-6)
        XCTAssertEqual(latSeries[1].value, 50.0, accuracy: 1e-6)
        XCTAssertEqual(latSeries[2].value, 60.0, accuracy: 1e-6)

        let lossSeries = hist.nodeLossSeries(uuid: "n1", rangeSecs: 600, pingData: pingData, nowMs: baseMs + 130_000)
        XCTAssertEqual(lossSeries.count, 3)
        XCTAssertEqual(lossSeries[0].value, 5.0, accuracy: 1e-6)
        XCTAssertEqual(lossSeries[1].value, 50.0, accuracy: 1e-6)
        XCTAssertEqual(lossSeries[2].value, 2.0, accuracy: 1e-6)

        let aggLat = hist.aggregateLatencySeries(rangeSecs: 600, pingRecords: ["n1": pingData], nowMs: baseMs + 130_000)
        XCTAssertEqual(aggLat.count, 3)
        XCTAssertEqual(aggLat.last?.value ?? -1, 60.0, accuracy: 1e-6)
    }

    func testSettingsStoreRoundTrip() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("probebar-test-\(UUID().uuidString)")
            .appendingPathComponent("settings.json")
        defer { try? FileManager.default.removeItem(at: tmp.deletingLastPathComponent()) }

        let store = SettingsStore(fileURL: tmp)
        var s = AppSettings.default
        s.backendURL = "  https://probe.example.com/// "
        s.backendKind = .cfsm
        s.credential = "  my-secret-password  "
        s.customUserAgent = "  cfsm-custom  "
        s.pollIntervalSecs = 120 // clamped to 60
        try store.save(s)

        let loaded = store.load()
        XCTAssertEqual(loaded.backendURL, "https://probe.example.com")
        XCTAssertEqual(loaded.backendKind, .cfsm)
        XCTAssertEqual(loaded.credential, "my-secret-password")
        XCTAssertEqual(loaded.customUserAgent, "cfsm-custom")
        XCTAssertEqual(loaded.pollIntervalSecs, 60)
        XCTAssertEqual(loaded.popoverHeight, PopoverHeightBounds.defaultHeight)
    }

    func testPopoverHeightBoundsAndPersistence() throws {
        // Below minimum clamps to minHeight
        XCTAssertEqual(PopoverHeightBounds.clamp(120), PopoverHeightBounds.minHeight)
        // Above hard max clamps to hardMaxHeight
        XCTAssertEqual(PopoverHeightBounds.clamp(2500), PopoverHeightBounds.hardMaxHeight)
        // Small screen available height overrides larger remembered height
        XCTAssertEqual(
            PopoverHeightBounds.clamp(900, availableScreenHeight: 700),
            700 - PopoverHeightBounds.screenMargin
        )
        // Tiny screen never drops below minHeight
        XCTAssertEqual(
            PopoverHeightBounds.clamp(500, availableScreenHeight: 300),
            PopoverHeightBounds.minHeight
        )
        // Non-finite input falls back cleanly
        XCTAssertEqual(PopoverHeightBounds.clamp(.nan), PopoverHeightBounds.defaultHeight)

        // Persisting height round-trips without flagging a connection change
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("probebar-height-\(UUID().uuidString)")
            .appendingPathComponent("settings.json")
        defer { try? FileManager.default.removeItem(at: tmp.deletingLastPathComponent()) }
        let store = SettingsStore(fileURL: tmp)
        var s1 = AppSettings.default
        s1.popoverHeight = 725.4
        s1.aggregateChartMetric = .cpu
        s1.nodeChartMetrics = ["cf:n1": .latency, "cf:n2": .loss]
        s1.nodeChartRanges = ["cf:n1": .twelveHours]
        try store.save(s1)
        let s2 = store.load()
        XCTAssertEqual(s2.popoverHeight, 725)
        XCTAssertEqual(s2.aggregateChartMetric, .cpu)
        XCTAssertEqual(s2.nodeChartMetrics["cf:n1"], .latency)
        XCTAssertEqual(s2.nodeChartMetrics["cf:n2"], .loss)
        XCTAssertEqual(s2.nodeChartRanges["cf:n1"], .twelveHours)
        XCTAssertFalse(s1.sanitized().connectionDiffers(from: s2))
    }
}
