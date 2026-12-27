using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using ProbeBar.Core;

namespace ProbeBar.Windows.Controls;

public sealed class QualityBarControl : Grid
{
    public event Action? LatencyClicked;
    public event Action? LossClicked;

    public QualityBarControl()
    {
        ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(46) });
        ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
    }

    public void Update(PingData pingData)
    {
        Children.Clear();
        var secondary = TryFindResource("TextSecondaryBrush") as Brush ?? Brushes.Gray;
        var green = TryFindResource("GreenBrush") as Brush ?? Brushes.LimeGreen;
        var orange = TryFindResource("OrangeBrush") as Brush ?? Brushes.Orange;
        var red = TryFindResource("RedBrush") as Brush ?? Brushes.Red;
        var empty = TryFindResource("CardBgBrush") as Brush ?? Brushes.DimGray;

        var title = new TextBlock
        {
            Text = "网络 1h",
            FontSize = 10.5,
            Foreground = secondary,
            VerticalAlignment = VerticalAlignment.Center
        };
        SetColumn(title, 0);
        Children.Add(title);

        var now = ProbeFormat.NowMs();
        const ulong windowMs = 3600UL * 1000;
        const ulong bucketMs = windowMs / 12;
        var start = now > windowMs ? now - windowMs : 0;

        var grouped = Enumerable.Range(0, 12).Select(_ => new List<PingPoint>()).ToArray();
        foreach (var p in pingData.Points)
        {
            if (p.TimestampMs < start) continue;
            int idx = (int)Math.Min(11UL, (p.TimestampMs - start) / bucketMs);
            grouped[idx].Add(p);
        }

        var cellsGrid = new Grid { Margin = new Thickness(4, 0, 6, 0), VerticalAlignment = VerticalAlignment.Center };
        for (int i = 0; i < 12; i++)
        {
            cellsGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            var pts = grouped[i];
            Brush cellBrush = empty;
            string tip = "该时段无探测记录";

            if (pts.Count > 0)
            {
                var ok = pts.Where(p => p.LatencyMs >= 0).Select(p => p.LatencyMs).ToList();
                double? avgLat = ok.Count > 0 ? ok.Average() : null;
                double avgLoss = pts.Average(p => p.LossShare ?? (p.LatencyMs < 0 ? 1.0 : 0.0));

                if (avgLoss >= 0.2 || avgLat is null) cellBrush = red;
                else if (avgLoss > 0.02 || avgLat >= 220) cellBrush = avgLat >= 220 ? red : orange;
                else if (avgLat >= 120) cellBrush = orange;
                else cellBrush = green;

                var latStr = avgLat is { } lv ? $"{(int)Math.Round(lv)} ms" : "超时";
                tip = $"平均延迟 {latStr} · 丢包 {avgLoss * 100:0.0}%（{pts.Count} 样本）";
            }

            var cell = new Border
            {
                Height = 8,
                CornerRadius = new CornerRadius(2),
                Margin = new Thickness(1, 0, 1, 0),
                Background = cellBrush,
                ToolTip = tip
            };
            SetColumn(cell, i);
            cellsGrid.Children.Add(cell);
        }
        SetColumn(cellsGrid, 1);
        Children.Add(cellsGrid);

        var summaryPanel = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            VerticalAlignment = VerticalAlignment.Center
        };
        if (pingData.Summary.LatencyMs is { } summaryLat)
        {
            var latBtn = new TextBlock
            {
                Text = $"{(int)Math.Round(summaryLat)}ms",
                FontSize = 10,
                FontWeight = FontWeights.Medium,
                Foreground = secondary,
                Cursor = Cursors.Hand,
                Margin = new Thickness(0, 0, 4, 0),
                ToolTip = "点击查看延迟曲线"
            };
            latBtn.MouseLeftButtonUp += (_, _) => LatencyClicked?.Invoke();
            summaryPanel.Children.Add(latBtn);
        }
        if (pingData.Summary.LossShare is { } summaryLoss)
        {
            var lossBtn = new TextBlock
            {
                Text = string.Format(CultureInfo.InvariantCulture, "{0:0.0}%", summaryLoss * 100),
                FontSize = 10,
                Foreground = summaryLoss == 0 ? secondary : (summaryLoss <= 0.05 ? orange : red),
                Cursor = Cursors.Hand,
                ToolTip = "点击查看丢包曲线"
            };
            lossBtn.MouseLeftButtonUp += (_, _) => LossClicked?.Invoke();
            summaryPanel.Children.Add(lossBtn);
        }
        SetColumn(summaryPanel, 2);
        Children.Add(summaryPanel);
    }
}
