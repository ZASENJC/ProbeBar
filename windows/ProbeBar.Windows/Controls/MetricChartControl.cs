using System.Globalization;
using System.Windows;
using System.Windows.Media;
using ProbeBar.Core;

namespace ProbeBar.Windows.Controls;

/// <summary>
/// Pure native WPF vector telemetry chart supporting dual-series network rates
/// and single-series CPU / Latency / Packet Loss curves with an explicit X-axis domain.
/// </summary>
public sealed class MetricChartControl : FrameworkElement
{
    private ChartMetric _metric = ChartMetric.Rate;
    private ChartRange _range = ChartRange.FifteenMinutes;
    private IReadOnlyList<NetPoint> _ratePoints = [];
    private IReadOnlyList<ScalarPoint> _scalarPoints = [];
    private double _maxRateY = 1024;
    private double _cpuWarnPct = 80;
    private bool _compact;

    public MetricChartControl()
    {
        SnapsToDevicePixels = false;
        UseLayoutRounding = false;
    }

    public void UpdateData(
        ChartMetric metric,
        ChartRange range,
        IReadOnlyList<NetPoint> ratePoints,
        IReadOnlyList<ScalarPoint> scalarPoints,
        double maxRateY,
        double cpuWarnPct = 80,
        bool compact = false)
    {
        _metric = metric;
        _range = range;
        _ratePoints = ratePoints;
        _scalarPoints = scalarPoints;
        _maxRateY = Math.Max(maxRateY, 1024);
        _cpuWarnPct = cpuWarnPct;
        _compact = compact;
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext dc)
    {
        base.OnRender(dc);
        double w = ActualWidth;
        double h = ActualHeight;
        if (w <= 20 || h <= 16) return;

        var dpi = VisualTreeHelper.GetDpi(this).PixelsPerDip;
        var textBrush = TryFindResource("TextSecondaryBrush") as Brush ?? Brushes.Gray;
        var tertiaryBrush = TryFindResource("TextTertiaryBrush") as Brush ?? Brushes.Gray;
        var gridBrush = TryFindResource("DividerBrush") as Brush ?? new SolidColorBrush(Color.FromArgb(30, 128, 128, 128));
        var accentColor = (TryFindResource("AccentBrush") as SolidColorBrush)?.Color ?? Color.FromRgb(59, 156, 255);
        var greenColor = (TryFindResource("GreenBrush") as SolidColorBrush)?.Color ?? Color.FromRgb(52, 211, 153);
        var cyanColor = (TryFindResource("CyanBrush") as SolidColorBrush)?.Color ?? Color.FromRgb(56, 189, 248);
        var purpleColor = (TryFindResource("PurpleBrush") as SolidColorBrush)?.Color ?? Color.FromRgb(192, 132, 252);
        var orangeColor = (TryFindResource("OrangeBrush") as SolidColorBrush)?.Color ?? Color.FromRgb(251, 146, 60);
        var redColor = (TryFindResource("RedBrush") as SolidColorBrush)?.Color ?? Color.FromRgb(248, 113, 113);

        var typeface = new Typeface(new FontFamily("Segoe UI"), FontStyles.Normal, FontWeights.Normal, FontStretches.Normal);

        int count = _metric == ChartMetric.Rate ? _ratePoints.Count : _scalarPoints.Count;
        if (count < 2)
        {
            var bgBrush = TryFindResource("CardBgBrush") as Brush ?? Brushes.Transparent;
            dc.DrawRoundedRectangle(bgBrush, null, new Rect(0, 0, w, h), 6, 6);
            string placeholder = count == 0
                ? _metric switch
                {
                    ChartMetric.Rate => "等待采样数据…",
                    ChartMetric.Latency => $"暂无 {_range.ShortLabel()} 延迟数据…",
                    ChartMetric.Loss => $"暂无 {_range.ShortLabel()} 丢包数据…",
                    ChartMetric.Cpu => $"等待 {_range.ShortLabel()} CPU 数据…",
                    _ => "等待数据…"
                }
                : "正在加载历史曲线…";
            var ft = new FormattedText(placeholder, CultureInfo.CurrentCulture, FlowDirection.LeftToRight, typeface, 10.5, textBrush, dpi);
            dc.DrawText(ft, new Point((w - ft.Width) / 2, (h - ft.Height) / 2));
            return;
        }

        double rightAxisW = _metric == ChartMetric.Rate ? 48 : 34;
        double bottomAxisH = 14;
        double topPad = 4;
        double leftPad = 2;
        double plotW = Math.Max(10, w - rightAxisW - leftPad);
        double plotH = Math.Max(10, h - bottomAxisH - topPad);

        var nowMs = (double)ProbeFormat.NowMs();
        double spanMs = (double)(int)_range * 1000.0;
        double minX = nowMs - spanMs;
        double maxX = nowMs;

        double maxY;
        Func<double, string> formatY;
        switch (_metric)
        {
            case ChartMetric.Rate:
                maxY = _maxRateY;
                formatY = ProbeFormat.CompactRate;
                break;
            case ChartMetric.Latency:
                double peakLat = _scalarPoints.Max(p => p.Value);
                maxY = Math.Max(50.0, Math.Ceiling(peakLat * 1.2));
                formatY = v => $"{(int)Math.Round(v)}ms";
                break;
            case ChartMetric.Loss:
                double peakLoss = _scalarPoints.Max(p => p.Value);
                maxY = Math.Min(100.0, Math.Max(10.0, Math.Ceiling(peakLoss * 1.25)));
                formatY = v => $"{Math.Round(v):0}%";
                break;
            case ChartMetric.Cpu:
            default:
                maxY = 100.0;
                formatY = v => $"{(int)Math.Round(v)}%";
                break;
        }

        // Gridlines & Y labels
        var gridPen = new Pen(gridBrush, 0.75);
        int yTicks = _compact ? 2 : 3;
        for (int i = 0; i < yTicks; i++)
        {
            double frac = yTicks == 1 ? 0 : (double)i / (yTicks - 1);
            double yVal = maxY * (1.0 - frac);
            double py = topPad + plotH * frac;
            dc.DrawLine(gridPen, new Point(leftPad, py), new Point(leftPad + plotW, py));

            var lbl = new FormattedText(formatY(yVal), CultureInfo.InvariantCulture, FlowDirection.LeftToRight, typeface, 9, tertiaryBrush, dpi);
            dc.DrawText(lbl, new Point(leftPad + plotW + 4, Math.Clamp(py - lbl.Height / 2, 0, h - bottomAxisH - lbl.Height)));
        }

        // Vertical dashed gridlines & X labels
        var dashedPen = new Pen(gridBrush, 0.65) { DashStyle = new DashStyle(new double[] { 2.5, 3.5 }, 0) };
        int xTicks = _compact ? 3 : 4;
        for (int i = 0; i < xTicks; i++)
        {
            double frac = (double)i / Math.Max(1, xTicks - 1);
            double ts = minX + spanMs * frac;
            double px = leftPad + plotW * frac;
            if (i > 0 && i < xTicks - 1)
                dc.DrawLine(dashedPen, new Point(px, topPad), new Point(px, topPad + plotH));

            var localTime = DateTimeOffset.FromUnixTimeMilliseconds((long)ts).ToLocalTime();
            var lbl = new FormattedText(localTime.ToString("HH:mm", CultureInfo.InvariantCulture), CultureInfo.InvariantCulture, FlowDirection.LeftToRight, typeface, 9, tertiaryBrush, dpi);
            double lx = i == 0 ? leftPad : (i == xTicks - 1 ? leftPad + plotW - lbl.Width : px - lbl.Width / 2);
            dc.DrawText(lbl, new Point(Math.Clamp(lx, 0, leftPad + plotW - lbl.Width), topPad + plotH + 2));
        }

        double MapX(ulong tsMs) => leftPad + Math.Clamp((tsMs - minX) / spanMs, 0, 1) * plotW;
        double MapY(double v) => topPad + (1.0 - Math.Clamp(v / Math.Max(maxY, 1e-6), 0, 1)) * plotH;

        dc.PushClip(new RectangleGeometry(new Rect(leftPad, topPad - 1, plotW, plotH + 2)));
        try
        {
            if (_metric == ChartMetric.Rate)
            {
                var downPts = _ratePoints.Select(p => new Point(MapX(p.TimestampMs), MapY(p.Down))).ToList();
                var upPts = _ratePoints.Select(p => new Point(MapX(p.TimestampMs), MapY(p.Up))).ToList();
                DrawSeries(dc, downPts, topPad + plotH, accentColor, 0.25);
                DrawSeries(dc, upPts, topPad + plotH, greenColor, 0.20);
            }
            else
            {
                Color lineColor = _metric switch
                {
                    ChartMetric.Latency => cyanColor,
                    ChartMetric.Loss => (_scalarPoints.Max(p => p.Value) >= 5.0 ? redColor : orangeColor),
                    ChartMetric.Cpu => (_scalarPoints.Max(p => p.Value) >= _cpuWarnPct ? orangeColor : purpleColor),
                    _ => accentColor
                };
                var pts = _scalarPoints.Select(p => new Point(MapX(p.TimestampMs), MapY(p.Value))).ToList();
                DrawSeries(dc, pts, topPad + plotH, lineColor, 0.26);
            }
        }
        finally
        {
            dc.Pop();
        }
    }

    private static void DrawSeries(DrawingContext dc, List<Point> pts, double baselineY, Color color, double fillTopOpacity)
    {
        if (pts.Count < 2) return;

        var lineGeo = new StreamGeometry();
        var areaGeo = new StreamGeometry();

        using (var lc = lineGeo.Open())
        using (var ac = areaGeo.Open())
        {
            lc.BeginFigure(pts[0], isFilled: false, isClosed: false);
            ac.BeginFigure(new Point(pts[0].X, baselineY), isFilled: true, isClosed: true);
            ac.LineTo(pts[0], isStroked: false, isSmoothJoin: false);

            for (int i = 0; i < pts.Count - 1; i++)
            {
                var p0 = i > 0 ? pts[i - 1] : pts[i];
                var p1 = pts[i];
                var p2 = pts[i + 1];
                var p3 = i + 2 < pts.Count ? pts[i + 2] : p2;

                // Monotone-clamped cubic Bezier control points to avoid overshoot below baseline
                double dx = (p2.X - p1.X) / 3.0;
                double m1 = (p2.Y - p0.Y) / 6.0;
                double m2 = (p3.Y - p1.Y) / 6.0;

                var c1 = new Point(p1.X + dx, Math.Clamp(p1.Y + m1, Math.Min(p1.Y, p2.Y) - 6, baselineY));
                var c2 = new Point(p2.X - dx, Math.Clamp(p2.Y - m2, Math.Min(p1.Y, p2.Y) - 6, baselineY));

                lc.BezierTo(c1, c2, p2, isStroked: true, isSmoothJoin: true);
                ac.BezierTo(c1, c2, p2, isStroked: false, isSmoothJoin: false);
            }

            ac.LineTo(new Point(pts[^1].X, baselineY), isStroked: false, isSmoothJoin: false);
        }

        lineGeo.Freeze();
        areaGeo.Freeze();

        var fillBrush = new LinearGradientBrush
        {
            StartPoint = new Point(0, 0),
            EndPoint = new Point(0, 1),
            GradientStops = new GradientStopCollection
            {
                new GradientStop(Color.FromArgb((byte)(fillTopOpacity * 255), color.R, color.G, color.B), 0),
                new GradientStop(Color.FromArgb(4, color.R, color.G, color.B), 1)
            }
        };
        fillBrush.Freeze();

        var pen = new Pen(new SolidColorBrush(color), 1.5)
        {
            StartLineCap = PenLineCap.Round,
            EndLineCap = PenLineCap.Round,
            LineJoin = PenLineJoin.Round
        };
        pen.Freeze();

        dc.DrawGeometry(fillBrush, null, areaGeo);
        dc.DrawGeometry(null, pen, lineGeo);
    }
}
