import Charts
import ProbeBarCore
import SwiftUI

/// Compact segmented pill bar for switching chart time range (5m / 15m / 1h / 6h / 12h).
struct ChartRangePicker: View {
    let selection: ChartRange
    let onSelect: (ChartRange) -> Void

    var body: some View {
        HStack(spacing: 1.5) {
            ForEach(ChartRange.allCases) { range in
                let active = selection == range
                Button {
                    onSelect(range)
                } label: {
                    Text(range.shortLabel)
                        .font(.system(size: 9.5, weight: active ? .semibold : .regular).monospacedDigit())
                        .foregroundStyle(active ? .primary : .secondary)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(active ? Color.primary.opacity(0.11) : .clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Unified native Swift Charts view supporting all 4 telemetry metrics with
/// an explicit X-axis domain matching the selected `ChartRange`.
struct MetricChartView: View {
    let metric: ChartMetric
    let range: ChartRange
    let ratePoints: [NetPoint]
    let scalarPoints: [ScalarPoint]
    let maxRateY: Double
    let cpuWarnPct: Double
    let height: CGFloat
    let compact: Bool

    init(
        metric: ChartMetric,
        range: ChartRange,
        ratePoints: [NetPoint],
        scalarPoints: [ScalarPoint],
        maxRateY: Double,
        cpuWarnPct: Double = 80,
        height: CGFloat = 76,
        compact: Bool = false
    ) {
        self.metric = metric
        self.range = range
        self.ratePoints = ratePoints
        self.scalarPoints = scalarPoints
        self.maxRateY = max(maxRateY, 1024)
        self.cpuWarnPct = cpuWarnPct
        self.height = height
        self.compact = compact
    }

    private var xDomain: ClosedRange<Date> {
        let now = Date()
        let start = now.addingTimeInterval(-Double(range.rawValue))
        return start...now
    }

    var body: some View {
        switch metric {
        case .rate:
            TrafficChartView(
                points: ratePoints,
                xDomain: xDomain,
                maxY: maxRateY,
                height: height,
                compact: compact
            )
        case .latency:
            let peak = scalarPoints.map(\.value).max() ?? 0
            let upper = max(50.0, (peak * 1.2).rounded(.up))
            ScalarChartView(
                points: scalarPoints,
                xDomain: xDomain,
                seriesName: "延迟",
                color: .cyan,
                upperBound: upper,
                height: height,
                compact: compact,
                emptyLabel: "暂无 \(range.shortLabel) 延迟数据…",
                formatY: { "\(Int($0.rounded()))ms" }
            )
        case .loss:
            let peak = scalarPoints.map(\.value).max() ?? 0
            let upper = min(100.0, max(10.0, (peak * 1.25).rounded(.up)))
            let color: Color = peak >= 5.0 ? .red : .orange
            ScalarChartView(
                points: scalarPoints,
                xDomain: xDomain,
                seriesName: "丢包",
                color: color,
                upperBound: upper,
                height: height,
                compact: compact,
                emptyLabel: "暂无 \(range.shortLabel) 丢包数据…",
                formatY: { String(format: "%.0f%%", $0) }
            )
        case .cpu:
            let peak = scalarPoints.map(\.value).max() ?? 0
            let color: Color = peak >= cpuWarnPct ? .orange : .purple
            ScalarChartView(
                points: scalarPoints,
                xDomain: xDomain,
                seriesName: "CPU",
                color: color,
                upperBound: 100.0,
                height: height,
                compact: compact,
                emptyLabel: "等待 \(range.shortLabel) CPU 数据…",
                formatY: { "\(Int($0.rounded()))%" }
            )
        }
    }
}

/// Native Swift Charts dual-series network rate chart (Upload + Download).
struct TrafficChartView: View {
    let points: [NetPoint]
    let xDomain: ClosedRange<Date>
    let maxY: Double
    let height: CGFloat
    let compact: Bool

    var body: some View {
        if points.count < 2 {
            chartPlaceholder(points.isEmpty ? "等待采样数据…" : "正在加载历史曲线…", height: height)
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
            .chartXScale(domain: xDomain)
            .chartYScale(domain: 0...maxY)
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: compact ? 3 : 4)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(.quaternary)
                    AxisValueLabel(format: .dateTime.hour().minute())
                        .font(.system(size: 8.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: compact ? 2 : 3)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(.quaternary.opacity(0.6))
                    if let bps = value.as(Double.self) {
                        AxisValueLabel {
                            Text(ProbeFormat.menuBarRate(bps))
                                .font(.system(size: 8.5).monospacedDigit())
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
    let xDomain: ClosedRange<Date>
    let seriesName: String
    let color: Color
    let upperBound: Double
    let height: CGFloat
    let compact: Bool
    let emptyLabel: String
    let formatY: (Double) -> String

    var body: some View {
        if points.count < 2 {
            chartPlaceholder(points.isEmpty ? emptyLabel : "正在加载历史曲线…", height: height)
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
            .chartXScale(domain: xDomain)
            .chartYScale(domain: 0...max(upperBound, 1))
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: compact ? 3 : 4)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                        .foregroundStyle(.quaternary)
                    AxisValueLabel(format: .dateTime.hour().minute())
                        .font(.system(size: 8.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: compact ? 2 : 3)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(.quaternary.opacity(0.6))
                    if let v = value.as(Double.self) {
                        AxisValueLabel {
                            Text(formatY(v))
                                .font(.system(size: 8.5).monospacedDigit())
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
