import Charts
import ProbeBarCore
import SwiftUI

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
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.quaternary.opacity(0.25))
                Text(points.isEmpty ? "等待采样数据…" : "正在累积曲线…")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(height: height)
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
