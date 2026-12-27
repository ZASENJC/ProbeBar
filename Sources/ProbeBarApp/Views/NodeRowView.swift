import ProbeBarCore
import SwiftUI

struct NodeRowView: View {
    let node: NodeSnapshot
    let badgeMode: NodeBadge
    let cpuWarn: Double
    let memWarn: Double
    let isExpanded: Bool
    let chartMetric: ChartMetric
    let chartRange: ChartRange
    let nodeRateSeries: [NetPoint]
    let nodeScalarSeries: [ScalarPoint]
    let maxRateY: Double
    let pingData: PingData?
    let onSelectChartMetric: (ChartMetric) -> Void
    let onSelectChartRange: (ChartRange) -> Void
    let onToggle: () -> Void

    @State private var isHeaderHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Collapsed header row — full-width hit target
            Button(action: onToggle) {
                HStack(spacing: 7) {
                    statusDot
                    Text(ProbeFormat.flagEmoji(for: node.region))
                        .font(.system(size: 13))
                    Text(node.name)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(node.online ? .primary : .secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 4)

                    trailingBadge

                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(isHeaderHovering ? Color.primary.opacity(0.035) : .clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
            .onHover { isHeaderHovering = $0 }

            // Expanded detail section — stays strictly inside the card frame
            if isExpanded {
                Divider()
                    .padding(.horizontal, 10)
                expandedBody
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isExpanded ? Color.primary.opacity(0.045) : Color.primary.opacity(0.025))
        )
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.primary.opacity(isExpanded ? 0.12 : 0.06), lineWidth: 0.75)
        )
    }

    private var statusDot: some View {
        let color: Color = if !node.online {
            .red
        } else if !node.hasMetrics {
            .secondary
        } else if node.cpuUsage >= cpuWarn || node.memPct >= memWarn {
            .orange
        } else {
            .green
        }
        return Circle()
            .fill(color)
            .frame(width: 7, height: 7)
    }

    @ViewBuilder
    private var trailingBadge: some View {
        if !node.online {
            BadgePill(text: "离线", tint: .red)
        } else if !node.hasMetrics {
            BadgePill(text: "未上报", tint: .secondary)
        } else {
            switch badgeMode {
            case .tags:
                HStack(spacing: 4) {
                    ForEach(node.tags.prefix(2), id: \.self) { tag in
                        BadgePill(text: tag, tint: .secondary)
                    }
                    if node.tags.count > 2 {
                        BadgePill(text: "+\(node.tags.count - 2)", tint: .secondary)
                    }
                }
            case .net:
                HStack(spacing: 4) {
                    BadgePill(text: "↑\(ProbeFormat.menuBarRate(node.netUp))", tint: .green, monospaced: true)
                    BadgePill(text: "↓\(ProbeFormat.menuBarRate(node.netDown))", tint: .accentColor, monospaced: true)
                }
            case .ping:
                HStack(spacing: 4) {
                    if let lat = node.latencyMs {
                        let c: Color = lat < 100 ? .green : (lat < 200 ? .orange : .red)
                        BadgePill(text: "\(Int(lat.rounded()))ms", tint: c, monospaced: true)
                    } else {
                        BadgePill(text: "—", tint: .secondary)
                    }
                    if let loss = node.lossShare {
                        let c: Color = loss == 0 ? .green : (loss <= 0.05 ? .orange : .red)
                        BadgePill(text: String(format: "%.1f%%", loss * 100), tint: c, monospaced: true)
                    }
                }
            case .expiry:
                let days = ProbeFormat.remainingDays(expiredAt: node.expiredAt)
                let tint: Color = {
                    guard let d = days else { return .secondary }
                    if d <= 0 { return .red }
                    if d <= 7 { return .orange }
                    return .secondary
                }()
                BadgePill(text: ProbeFormat.expiryBadge(expiredAt: node.expiredAt), tint: tint, monospaced: true)
            }
        }
    }

    @ViewBuilder
    private var expandedBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            if node.online && node.hasMetrics {
                // Resource bars — clicking CPU selects CPU chart
                VStack(spacing: 4) {
                    Button {
                        onSelectChartMetric(.cpu)
                    } label: {
                        MetricBarRow(
                            label: "CPU",
                            valueText: String(format: "%.1f%%", node.cpuUsage),
                            ratio: node.cpuUsage / 100.0,
                            tint: node.cpuUsage >= cpuWarn ? .orange : .purple,
                            detail: node.loadAvg.isEmpty ? "点击查看 CPU 曲线" : "负载 \(node.loadAvg)（点击查看 CPU 曲线）"
                        )
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(chartMetric == .cpu ? Color.purple.opacity(0.13) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(chartMetric == .cpu ? Color.purple.opacity(0.38) : Color.clear, lineWidth: 0.8)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    MetricBarRow(
                        label: "内存",
                        valueText: node.ramTotal > 0 ? String(format: "%.0f%%", node.memPct) : "—",
                        ratio: node.memPct / 100.0,
                        tint: node.memPct >= memWarn ? .orange : .accentColor,
                        detail: node.ramTotal > 0
                            ? "\(ProbeFormat.bytes(node.ramUsed)) / \(ProbeFormat.bytes(node.ramTotal))"
                            : nil
                    )
                    .padding(.horizontal, 5)

                    MetricBarRow(
                        label: "磁盘",
                        valueText: node.diskTotal > 0 ? String(format: "%.0f%%", node.diskPct) : "—",
                        ratio: node.diskPct / 100.0,
                        tint: node.diskPct >= 90 ? .red : .teal,
                        detail: node.diskTotal > 0
                            ? "\(ProbeFormat.bytes(node.diskUsed)) / \(ProbeFormat.bytes(node.diskTotal))"
                            : nil
                    )
                    .padding(.horizontal, 5)

                    if node.trafficLimit > 0 {
                        MetricBarRow(
                            label: node.trafficPeriod.isEmpty ? "流量" : "\(node.trafficPeriod)流量",
                            valueText: String(format: "%.0f%%", node.trafficPct),
                            ratio: node.trafficPct / 100.0,
                            tint: node.trafficPct >= 90 ? .red : (node.trafficPct >= 75 ? .orange : .indigo),
                            detail: "\(ProbeFormat.bytes(node.trafficUsed)) / \(ProbeFormat.bytes(node.trafficLimit))"
                        )
                        .padding(.horizontal, 5)
                    }
                }

                // Interactive metric elements: click Rate / Latency / Loss directly to drive chart
                HStack(spacing: 5) {
                    NodeMetricTrigger(
                        label: "实时速率",
                        value: "↑\(ProbeFormat.menuBarRate(node.netUp)) ↓\(ProbeFormat.menuBarRate(node.netDown))",
                        tint: .accentColor,
                        selected: chartMetric == .rate
                    ) {
                        onSelectChartMetric(.rate)
                    }

                    NodeMetricTrigger(
                        label: "延迟",
                        value: node.latencyMs.map { "\(Int($0.rounded())) ms" } ?? "—",
                        tint: .cyan,
                        selected: chartMetric == .latency
                    ) {
                        onSelectChartMetric(.latency)
                    }

                    NodeMetricTrigger(
                        label: "丢包",
                        value: node.lossShare.map { String(format: "%.1f%%", $0 * 100.0) } ?? "—",
                        tint: (node.lossShare ?? 0) >= 0.05 ? .red : .orange,
                        selected: chartMetric == .loss
                    ) {
                        onSelectChartMetric(.loss)
                    }
                }

                // Cumulative network & system specs (non-lazy 2-column layout)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .top, spacing: 8) {
                        InfoCell(label: "累计流量", value: "↑\(ProbeFormat.bytes(node.totalUp))  ↓\(ProbeFormat.bytes(node.totalDown))")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        InfoCell(label: "运行时间", value: ProbeFormat.uptime(node.uptimeSecs))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack(alignment: .top, spacing: 8) {
                        InfoCell(label: "连接数", value: "TCP \(node.tcp) · UDP \(node.udp)")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let exp = node.expiredAt {
                            InfoCell(label: "到期", value: "\(exp) (\(ProbeFormat.expiryBadge(expiredAt: exp)))")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else if !node.os.isEmpty {
                            InfoCell(label: "系统", value: node.arch.isEmpty ? node.os : "\(node.os) (\(node.arch))")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    if node.expiredAt != nil && !node.os.isEmpty {
                        InfoCell(label: "系统", value: node.arch.isEmpty ? node.os : "\(node.os) (\(node.arch))")
                    }
                }
                .padding(.horizontal, 2)

                // Per-carrier live RTT pills — clicking any pill selects Latency chart
                if !node.probes.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(node.probes) { probe in
                                let (text, tint): (String, Color) = {
                                    guard let ms = probe.latencyMs else { return ("\(probe.label) 超时", .red) }
                                    let c: Color = ms < 100 ? .green : (ms < 200 ? .orange : .red)
                                    let lossNote = (probe.lossPct ?? 0) > 0 ? String(format: " %.0f%%", probe.lossPct ?? 0) : ""
                                    return ("\(probe.label) \(Int(ms.rounded()))ms\(lossNote)", c)
                                }()
                                Button {
                                    onSelectChartMetric(.latency)
                                } label: {
                                    BadgePill(text: text, tint: tint, monospaced: true)
                                }
                                .buttonStyle(.plain)
                                .help("点击查看延迟曲线")
                            }
                        }
                    }
                }

                // 1-hour network quality bar (12 buckets x 5 min)
                if let ping = pingData, !ping.points.isEmpty {
                    PingQualityBar(
                        pingData: ping,
                        onSelectLatency: { onSelectChartMetric(.latency) },
                        onSelectLoss: { onSelectChartMetric(.loss) }
                    )
                }

                // Per-node chart driven by clicking elements above + independent 5m/15m/1h/6h/12h range
                VStack(spacing: 4) {
                    HStack(spacing: 6) {
                        HStack(spacing: 3.5) {
                            Image(systemName: chartMetric.symbolName)
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(metricTint(chartMetric))
                            Text(chartMetric.fullLabel)
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        ChartRangePicker(selection: chartRange, onSelect: onSelectChartRange)
                    }

                    MetricChartView(
                        metric: chartMetric,
                        range: chartRange,
                        ratePoints: nodeRateSeries,
                        scalarPoints: nodeScalarSeries,
                        maxRateY: maxRateY,
                        cpuWarnPct: cpuWarn,
                        height: 62,
                        compact: true
                    )
                }
            } else {
                HStack(spacing: 8) {
                    Text(node.online ? "节点已连接，等待首次指标上报…" : "节点当前离线")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let exp = node.expiredAt {
                        Text("到期 \(exp)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                if node.totalUp > 0 || node.totalDown > 0 {
                    InfoCell(label: "累计流量", value: "↑\(ProbeFormat.bytes(node.totalUp))  ↓\(ProbeFormat.bytes(node.totalDown))")
                }
            }
        }
    }

    private func metricTint(_ metric: ChartMetric) -> Color {
        switch metric {
        case .rate: .accentColor
        case .latency: .cyan
        case .loss: .orange
        case .cpu: .purple
        }
    }
}

private struct NodeMetricTrigger: View {
    let label: String
    let value: String
    let tint: Color
    let selected: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 3) {
                    Text(label)
                        .font(.system(size: 9.5, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? tint : .secondary)
                    Spacer(minLength: 0)
                    if selected {
                        Circle()
                            .fill(tint)
                            .frame(width: 4, height: 4)
                    }
                }
                Text(value)
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(selected ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? tint.opacity(0.13) : Color.primary.opacity(isHovering ? 0.06 : 0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(selected ? tint.opacity(0.4) : Color.primary.opacity(0.05), lineWidth: 0.75)
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("点击在下方图表显示「\(label)」")
    }
}

private struct BadgePill: View {
    let text: String
    let tint: Color
    var monospaced = false

    var body: some View {
        Text(text)
            .font(monospaced ? .system(size: 10, weight: .medium).monospacedDigit() : .system(size: 10, weight: .medium))
            .foregroundStyle(tint == .secondary ? Color.secondary : tint)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(tint.opacity(tint == .secondary ? 0.12 : 0.14))
            )
            .lineLimit(1)
    }
}

private struct MetricBarRow: View {
    let label: String
    let valueText: String
    let ratio: Double
    let tint: Color
    let detail: String?

    var body: some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .leading)

            Canvas { ctx, size in
                let bg = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.height / 2)
                ctx.fill(bg, with: .color(.primary.opacity(0.08)))
                let fillW = max(0, min(1, ratio)) * size.width
                if fillW > 0 {
                    let fg = Path(
                        roundedRect: CGRect(x: 0, y: 0, width: fillW, height: size.height),
                        cornerRadius: size.height / 2
                    )
                    ctx.fill(fg, with: .color(tint))
                }
            }
            .frame(height: 5.5)

            Text(valueText)
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .frame(width: 38, alignment: .trailing)
        }
        .help(detail ?? "\(label) \(valueText)")
    }
}

private struct InfoCell: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
            Text(value)
                .font(.system(size: 10.5).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}

private struct PingQualityBar: View {
    let pingData: PingData
    let onSelectLatency: () -> Void
    let onSelectLoss: () -> Void

    private struct Bucket: Identifiable {
        let id: Int
        let avgLatency: Double?
        let avgLoss: Double?
        let count: Int
    }

    private var buckets: [Bucket] {
        let now = ProbeFormat.nowMs()
        let windowMs: UInt64 = 3600 * 1000
        let bucketMs: UInt64 = windowMs / 12
        let start = now > windowMs ? now - windowMs : 0

        var grouped = Array(repeating: [PingPoint](), count: 12)
        for p in pingData.points where p.timestampMs >= start {
            let idx = min(11, Int((p.timestampMs - start) / bucketMs))
            grouped[idx].append(p)
        }
        return grouped.enumerated().map { idx, pts in
            guard !pts.isEmpty else {
                return Bucket(id: idx, avgLatency: nil, avgLoss: nil, count: 0)
            }
            let ok = pts.map(\.latencyMs).filter { $0 >= 0 }
            let lat = ok.isEmpty ? nil : ok.reduce(0, +) / Double(ok.count)
            let loss = pts.reduce(0.0) { $0 + ($1.lossShare ?? ($1.latencyMs < 0 ? 1.0 : 0.0)) } / Double(pts.count)
            return Bucket(id: idx, avgLatency: lat, avgLoss: loss, count: pts.count)
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Text("网络 1h")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .leading)

            HStack(spacing: 2.5) {
                ForEach(buckets) { b in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(bucketColor(b))
                        .frame(height: 8)
                        .help(bucketHelp(b))
                }
            }

            HStack(spacing: 4) {
                if let lat = pingData.summary.latencyMs {
                    Button {
                        onSelectLatency()
                    } label: {
                        Text("\(Int(lat.rounded()))ms")
                            .font(.system(size: 10, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("点击查看延迟曲线")
                }
                if let loss = pingData.summary.lossShare {
                    Button {
                        onSelectLoss()
                    } label: {
                        Text(String(format: "%.1f%%", loss * 100))
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(loss == 0 ? .secondary : (loss <= 0.05 ? Color.orange : Color.red))
                    }
                    .buttonStyle(.plain)
                    .help("点击查看丢包曲线")
                }
            }
            .frame(minWidth: 52, alignment: .trailing)
        }
    }

    private func bucketColor(_ b: Bucket) -> Color {
        guard b.count > 0 else { return Color.primary.opacity(0.08) }
        let loss = b.avgLoss ?? 0
        if loss >= 0.2 || b.avgLatency == nil { return .red }
        if loss > 0.02 { return .orange }
        if let lat = b.avgLatency {
            if lat >= 220 { return .red }
            if lat >= 120 { return .orange }
        }
        return .green
    }

    private func bucketHelp(_ b: Bucket) -> String {
        guard b.count > 0 else { return "该时段无探测记录" }
        let latStr = b.avgLatency.map { "\(Int($0.rounded())) ms" } ?? "超时"
        let lossStr = b.avgLoss.map { String(format: "%.1f%%", $0 * 100) } ?? "0%"
        return "平均延迟 \(latStr) · 丢包 \(lossStr)（\(b.count) 样本）"
    }
}
