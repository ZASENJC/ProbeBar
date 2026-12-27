import AppKit
import Charts
import ProbeBarCore
import SwiftUI

/// Compact native dropdown button for switching chart telemetry between
/// 速率 / 延迟 / 丢包 / CPU. Renders an exact-sized SwiftUI pill and opens a
/// genuine AppKit `NSMenu` so macOS `NSPopUpButton` never overrides icon/text sizing.
struct ChartMetricSwitcher: View {
    let selection: ChartMetric
    let onSelect: (ChartMetric) -> Void

    @State private var isHovering = false
    @State private var anchorView: NSView?

    var body: some View {
        Button {
            showNativeMenu()
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: selection.symbolName)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(metricTint(selection))
                    .frame(width: 11, height: 11)
                Text(selection.label)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.primary)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 7.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(isHovering ? 0.12 : 0.07))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .background(MenuAnchorRepresentable(anchorView: $anchorView))
        .help("切换实时图表指标：速率 / 延迟 / 丢包 / CPU")
    }

    private func showNativeMenu() {
        guard let anchor = anchorView else { return }
        let menu = NSMenu()
        let coordinator = MetricMenuTarget(onSelect: onSelect)
        for metric in ChartMetric.allCases {
            let item = NSMenuItem(
                title: metric.fullLabel,
                action: #selector(MetricMenuTarget.pick(_:)),
                keyEquivalent: ""
            )
            item.target = coordinator
            item.representedObject = metric
            item.state = (metric == selection) ? .on : .off
            if let img = NSImage(systemSymbolName: metric.symbolName, accessibilityDescription: metric.fullLabel) {
                let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
                item.image = img.withSymbolConfiguration(cfg) ?? img
            }
            menu.addItem(item)
        }
        // Keep coordinator alive for the synchronous duration of `popUp`.
        _ = withExtendedLifetime(coordinator) {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: anchor)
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

@MainActor
private final class MetricMenuTarget: NSObject {
    let onSelect: (ChartMetric) -> Void

    init(onSelect: @escaping (ChartMetric) -> Void) {
        self.onSelect = onSelect
    }

    @objc func pick(_ sender: NSMenuItem) {
        if let metric = sender.representedObject as? ChartMetric {
            onSelect(metric)
        }
    }
}

private final class PassThroughAnchorView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private struct MenuAnchorRepresentable: NSViewRepresentable {
    @Binding var anchorView: NSView?

    func makeNSView(context: Context) -> NSView {
        let view = PassThroughAnchorView()
        DispatchQueue.main.async {
            anchorView = view
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if anchorView !== nsView {
            DispatchQueue.main.async {
                anchorView = nsView
            }
        }
    }
}

/// Unified native Swift Charts view supporting all 4 telemetry metrics.
struct MetricChartView: View {
    let metric: ChartMetric
    let ratePoints: [NetPoint]
    let scalarPoints: [ScalarPoint]
    let maxRateY: Double
    let cpuWarnPct: Double
    let height: CGFloat
    let compact: Bool

    init(
        metric: ChartMetric,
        ratePoints: [NetPoint],
        scalarPoints: [ScalarPoint],
        maxRateY: Double,
        cpuWarnPct: Double = 80,
        height: CGFloat = 76,
        compact: Bool = false
    ) {
        self.metric = metric
        self.ratePoints = ratePoints
        self.scalarPoints = scalarPoints
        self.maxRateY = max(maxRateY, 1024)
        self.cpuWarnPct = cpuWarnPct
        self.height = height
        self.compact = compact
    }

    var body: some View {
        switch metric {
        case .rate:
            TrafficChartView(
                points: ratePoints,
                maxY: maxRateY,
                height: height,
                compact: compact
            )
        case .latency:
            let peak = scalarPoints.map(\.value).max() ?? 0
            let upper = max(50.0, (peak * 1.2).rounded(.up))
            ScalarChartView(
                points: scalarPoints,
                seriesName: "延迟",
                color: .cyan,
                upperBound: upper,
                height: height,
                compact: compact,
                emptyLabel: "暂无延迟采样…",
                formatY: { "\(Int($0.rounded()))ms" }
            )
        case .loss:
            let peak = scalarPoints.map(\.value).max() ?? 0
            let upper = min(100.0, max(10.0, (peak * 1.25).rounded(.up)))
            let color: Color = peak >= 5.0 ? .red : .orange
            ScalarChartView(
                points: scalarPoints,
                seriesName: "丢包",
                color: color,
                upperBound: upper,
                height: height,
                compact: compact,
                emptyLabel: "暂无丢包采样…",
                formatY: { String(format: "%.0f%%", $0) }
            )
        case .cpu:
            let peak = scalarPoints.map(\.value).max() ?? 0
            let color: Color = peak >= cpuWarnPct ? .orange : .purple
            ScalarChartView(
                points: scalarPoints,
                seriesName: "CPU",
                color: color,
                upperBound: 100.0,
                height: height,
                compact: compact,
                emptyLabel: "等待 CPU 采样…",
                formatY: { "\(Int($0.rounded()))%" }
            )
        }
    }
}

/// Native Swift Charts dual-series network rate chart (Upload + Download).
struct TrafficChartView: View {
    let points: [NetPoint]
    let maxY: Double
    let height: CGFloat
    let compact: Bool

    init(points: [NetPoint], maxY: Double, height: CGFloat = 78, compact: Bool = false) {
        self.points = points
        self.maxY = max(maxY, 1024)
        self.height = height
        self.compact = compact
    }

    var body: some View {
        if points.count < 2 {
            chartPlaceholder(points.isEmpty ? "等待采样数据…" : "正在累积曲线…", height: height)
        } else {
            Chart {
                ForEach(points) { pt in
                    AreaMark(
                        x: .value("时间", pt.date),
                        y: .value("下行", pt.down),
                        series: .value("方向", "下行")
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.accentColor.opacity(0.26), Color.accentColor.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.monotone)

                    LineMark(
                        x: .value("时间", pt.date),
                        y: .value("下行", pt.down),
                        series: .value("方向", "下行")
                    )
                    .foregroundStyle(Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                    .interpolationMethod(.monotone)

                    AreaMark(
                        x: .value("时间", pt.date),
                        y: .value("上行", pt.up),
                        series: .value("方向", "上行")
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.green.opacity(0.22), Color.green.opacity(0.01)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.monotone)

                    LineMark(
                        x: .value("时间", pt.date),
                        y: .value("上行", pt.up),
                        series: .value("方向", "上行")
                    )
                    .foregroundStyle(Color.green)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                    .interpolationMethod(.monotone)
                }
            }
            .chartYScale(domain: 0...maxY)
            .chartLegend(.hidden)
            .chartXAxis {
                if !compact {
                    AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                            .foregroundStyle(.quaternary)
                        AxisValueLabel(format: .dateTime.hour().minute())
                            .font(.system(size: 9).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: compact ? 2 : 3)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(.quaternary.opacity(0.6))
                    if let bps = value.as(Double.self) {
                        AxisValueLabel {
                            Text(ProbeFormat.menuBarRate(bps))
                                .font(.system(size: 9).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .frame(height: height)
        }
    }
}

/// Native Swift Charts single-series telemetry chart for Latency / Loss / CPU.
private struct ScalarChartView: View {
    let points: [ScalarPoint]
    let seriesName: String
    let color: Color
    let upperBound: Double
    let height: CGFloat
    let compact: Bool
    let emptyLabel: String
    let formatY: (Double) -> String

    var body: some View {
        if points.count < 2 {
            chartPlaceholder(points.isEmpty ? emptyLabel : "正在累积曲线…", height: height)
        } else {
            Chart {
                ForEach(points) { pt in
                    AreaMark(
                        x: .value("时间", pt.date),
                        y: .value(seriesName, pt.value)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [color.opacity(0.28), color.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.monotone)

                    LineMark(
                        x: .value("时间", pt.date),
                        y: .value(seriesName, pt.value)
                    )
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                    .interpolationMethod(.monotone)
                }
            }
            .chartYScale(domain: 0...max(upperBound, 1))
            .chartLegend(.hidden)
            .chartXAxis {
                if !compact {
                    AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                            .foregroundStyle(.quaternary)
                        AxisValueLabel(format: .dateTime.hour().minute())
                            .font(.system(size: 9).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: compact ? 2 : 3)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(.quaternary.opacity(0.6))
                    if let v = value.as(Double.self) {
                        AxisValueLabel {
                            Text(formatY(v))
                                .font(.system(size: 9).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .frame(height: height)
        }
    }
}

private func chartPlaceholder(_ text: String, height: CGFloat) -> some View {
    ZStack {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(.quaternary.opacity(0.25))
        Text(text)
            .font(.caption2)
            .foregroundStyle(.secondary)
    }
    .frame(height: height)
}
