using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Shapes;
using ProbeBar.Core;
using ProbeBar.Windows.Controls;
using ProbeBar.Windows.Native;
using ProbeBar.Windows.ViewModels;
using WinForms = System.Windows.Forms;

namespace ProbeBar.Windows.Windows;

public partial class FlyoutWindow : Window
{
    private readonly AppViewModel _vm;
    private bool _isDraggingResize;
    private double _dragStartScreenY;
    private double _dragStartHeight;
    private double _dragStartBottom;
    private DateTime _lastDeactivatedUtc = DateTime.MinValue;
    private bool _contextMenuOpen;

    public FlyoutWindow(AppViewModel vm)
    {
        InitializeComponent();
        _vm = vm;
        _vm.StateChanged += RefreshUI;
        ThemeManager.ThemeChanged += OnThemeChanged;
        SourceInitialized += (_, _) => ApplyDwm();
        Deactivated += OnWindowDeactivated;
        PreviewKeyDown += (_, e) =>
        {
            if (e.Key == Key.Escape) Hide();
        };
    }

    private void OnThemeChanged(bool isDark)
    {
        ApplyDwm();
        RefreshUI();
    }

    private void ApplyDwm()
    {
        bool backdropApplied = DwmBackdrop.Apply(this, ThemeManager.IsDark, useAcrylic: true);
        RootSurface.Background = (Brush)(TryFindResource(backdropApplied ? "WindowOverlayBrush" : "WindowFallbackBrush")
                                         ?? Brushes.Transparent);
    }

    public void ToggleNearTray()
    {
        if (IsVisible)
        {
            Hide();
            return;
        }
        // Prevent reopen right after clicking the tray icon deactivated the window.
        if ((DateTime.UtcNow - _lastDeactivatedUtc).TotalMilliseconds < 220)
            return;
        ShowNearTray();
    }

    public void ShowNearTray()
    {
        ApplyStoredHeightAndPosition();
        RefreshUI();
        Show();
        Activate();
    }

    public void ApplyStoredHeightAndPosition()
    {
        var cursor = WinForms.Cursor.Position;
        var screen = WinForms.Screen.FromPoint(cursor);
        var wa = screen.WorkingArea;

        var dpi = VisualTreeHelper.GetDpi(this);
        double scaleX = dpi.DpiScaleX > 0 ? dpi.DpiScaleX : 1.0;
        double scaleY = dpi.DpiScaleY > 0 ? dpi.DpiScaleY : 1.0;

        double waLeft = wa.Left / scaleX;
        double waTop = wa.Top / scaleY;
        double waWidth = wa.Width / scaleX;
        double waHeight = wa.Height / scaleY;

        double clampedH = PopoverHeightBounds.Clamp(_vm.Settings.PopoverHeight, waHeight);
        Height = clampedH;

        const double margin = 10;
        double desiredLeft = (cursor.X / scaleX) - (Width / 2);
        Left = Math.Clamp(desiredLeft, waLeft + margin, waLeft + waWidth - Width - margin);
        Top = Math.Max(waTop + margin, waTop + waHeight - clampedH - margin);
    }

    private void OnWindowDeactivated(object? sender, EventArgs e)
    {
        if (_contextMenuOpen || _vm.IsPinned || _vm.Settings.KeepPopoverOpen) return;
        _lastDeactivatedUtc = DateTime.UtcNow;
        Hide();
    }

    // MARK: - Top Resize Handle

    private void TopResizeHandle_MouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (e.ClickCount == 2)
        {
            _vm.ResetPopoverHeight();
            return;
        }
        _isDraggingResize = true;
        _dragStartScreenY = PointToScreen(e.GetPosition(this)).Y;
        _dragStartHeight = Height;
        _dragStartBottom = Top + Height;
        TopResizeHandle.CaptureMouse();
    }

    private void TopResizeHandle_MouseMove(object sender, MouseEventArgs e)
    {
        if (!_isDraggingResize) return;
        var dpi = VisualTreeHelper.GetDpi(this);
        double scaleY = dpi.DpiScaleY > 0 ? dpi.DpiScaleY : 1.0;

        double curScreenY = PointToScreen(e.GetPosition(this)).Y;
        double deltaDip = (_dragStartScreenY - curScreenY) / scaleY;

        var screen = WinForms.Screen.FromPoint(WinForms.Cursor.Position);
        double waHeight = screen.WorkingArea.Height / scaleY;
        double waTop = screen.WorkingArea.Top / scaleY;

        double nextH = PopoverHeightBounds.Clamp(_dragStartHeight + deltaDip, waHeight);
        Height = nextH;
        Top = Math.Max(waTop + 8, _dragStartBottom - nextH);
    }

    private void TopResizeHandle_MouseLeftButtonUp(object sender, MouseButtonEventArgs e)
    {
        if (!_isDraggingResize) return;
        _isDraggingResize = false;
        TopResizeHandle.ReleaseMouseCapture();
        _vm.SavePopoverHeight(Height);
    }

    // MARK: - Header & Filter Events

    private void PinButton_Click(object sender, RoutedEventArgs e)
    {
        _vm.IsPinned = !_vm.IsPinned;
        RefreshUI();
    }

    private void RefreshButton_Click(object sender, RoutedEventArgs e) => _vm.ReconnectNow();

    private void OpenWebButton_Click(object sender, RoutedEventArgs e)
    {
        Hide();
        _vm.OpenWebDashboard();
    }

    private void SettingsButton_Click(object sender, RoutedEventArgs e)
    {
        Hide();
        _vm.RequestOpenSettings();
    }

    private void SearchBox_TextChanged(object sender, TextChangedEventArgs e)
    {
        _vm.SearchQuery = SearchBox.Text;
        SearchPlaceholder.Visibility = string.IsNullOrEmpty(SearchBox.Text) ? Visibility.Visible : Visibility.Collapsed;
        RebuildNodeList();
    }

    private void ShowPopupMenu(ContextMenu menu, UIElement target)
    {
        _contextMenuOpen = true;
        menu.Closed += (_, _) => _contextMenuOpen = false;
        menu.PlacementTarget = target;
        menu.Placement = System.Windows.Controls.Primitives.PlacementMode.Bottom;
        menu.IsOpen = true;
    }

    private void GroupFilterBtn_Click(object sender, RoutedEventArgs e)
    {
        var menu = new ContextMenu();
        var allItem = new MenuItem { Header = "全部分组", IsCheckable = true, IsChecked = _vm.SelectedGroup is null };
        allItem.Click += (_, _) => { _vm.SelectedGroup = null; RefreshUI(); };
        menu.Items.Add(allItem);
        menu.Items.Add(new Separator());
        foreach (var grp in _vm.AvailableGroups)
        {
            var g = grp;
            var mi = new MenuItem
            {
                Header = ProbeFormat.GroupDisplayName(g),
                IsCheckable = true,
                IsChecked = _vm.SelectedGroup == g
            };
            mi.Click += (_, _) => { _vm.SelectedGroup = g; RefreshUI(); };
            menu.Items.Add(mi);
        }
        ShowPopupMenu(menu, GroupFilterBtn);
    }

    private void TagFilterBtn_Click(object sender, RoutedEventArgs e)
    {
        var menu = new ContextMenu();
        var clearItem = new MenuItem { Header = "清除标签筛选", IsEnabled = _vm.SelectedTags.Count > 0 };
        clearItem.Click += (_, _) => { _vm.SelectedTags.Clear(); RefreshUI(); };
        menu.Items.Add(clearItem);
        menu.Items.Add(new Separator());
        foreach (var tag in _vm.AvailableTags)
        {
            var t = tag;
            var mi = new MenuItem { Header = t, IsCheckable = true, IsChecked = _vm.SelectedTags.Contains(t) };
            mi.Click += (_, _) =>
            {
                if (!_vm.SelectedTags.Remove(t)) _vm.SelectedTags.Add(t);
                RefreshUI();
            };
            menu.Items.Add(mi);
        }
        ShowPopupMenu(menu, TagFilterBtn);
    }

    private void SortBtn_Click(object sender, RoutedEventArgs e)
    {
        var menu = new ContextMenu();
        foreach (var key in NodeSortKeyExtensions.All)
        {
            var k = key;
            bool active = _vm.SortKey == k;
            var mi = new MenuItem
            {
                Header = active ? $"{k.Label()} ({(_vm.SortAscending ? "↑" : "↓")})" : k.Label(),
                IsCheckable = true,
                IsChecked = active
            };
            mi.Click += (_, _) => _vm.SetSort(k);
            menu.Items.Add(mi);
        }
        ShowPopupMenu(menu, SortBtn);
    }

    // MARK: - Dynamic UI Refresh

    private Brush ResBrush(string key, Brush fallback) => TryFindResource(key) as Brush ?? fallback;

    private void RefreshUI()
    {
        if (!IsVisible && !IsLoaded) return;

        var snap = _vm.Snapshot;
        var agg = _vm.Aggregate;

        // Header
        HeaderStatusDot.Fill = _vm.TrayState.Severity switch
        {
            StatusSeverity.Ok => ResBrush("GreenBrush", Brushes.LimeGreen),
            StatusSeverity.Warn => ResBrush("OrangeBrush", Brushes.Orange),
            _ => ResBrush("RedBrush", Brushes.Red)
        };
        SiteTitleText.Text = string.IsNullOrWhiteSpace(snap.SiteTitle) ? "ProbeBar" : snap.SiteTitle;
        SiteSubtitleText.Text = snap.BackendOk
            ? $"在线 {agg.Online}/{agg.Total} · 内存 {(int)Math.Round(agg.MemPct)}%"
            : (snap.Error ?? "未连接");
        PinPath.Stroke = _vm.IsPinned ? ResBrush("AccentBrush", Brushes.DodgerBlue) : ResBrush("TextSecondaryBrush", Brushes.Gray);

        // Error banner
        if (!snap.BackendOk && !string.IsNullOrWhiteSpace(snap.Error))
        {
            ErrorBanner.Visibility = Visibility.Visible;
            ErrorBannerText.Text = snap.Error;
        }
        else
        {
            ErrorBanner.Visibility = Visibility.Collapsed;
        }

        bool hasData = snap.BackendOk || snap.Nodes.Count > 0;
        SummarySection.Visibility = hasData ? Visibility.Visible : Visibility.Collapsed;
        FilterBar.Visibility = hasData ? Visibility.Visible : Visibility.Collapsed;

        GroupFilterBtn.Visibility = _vm.AvailableGroups.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
        TagFilterBtn.Visibility = _vm.AvailableTags.Count > 0 ? Visibility.Visible : Visibility.Collapsed;

        if (hasData)
        {
            RebuildSummarySection(agg);
        }

        RebuildNodeList();

        // Footer
        FooterProviderText.Text = snap.Provider is { } p
            ? $"{p.Label()} · {snap.Transport.Label()}"
            : snap.Transport.Label();
        if (snap.LastUpdateMs > 0 && snap.BackendOk)
        {
            var local = DateTimeOffset.FromUnixTimeMilliseconds((long)snap.LastUpdateMs).ToLocalTime();
            FooterTimeText.Text = local.ToString("HH:mm:ss", CultureInfo.InvariantCulture);
        }
        else
        {
            FooterTimeText.Text = "";
        }
    }

    private void RebuildSummarySection(FleetAggregate agg)
    {
        var active = _vm.Settings.AggregateChartMetric;
        var accent = ResBrush("AccentBrush", Brushes.DodgerBlue);
        var purple = ResBrush("PurpleBrush", Brushes.MediumPurple);
        var cyan = ResBrush("CyanBrush", Brushes.DeepSkyBlue);
        var orange = ResBrush("OrangeBrush", Brushes.Orange);
        var red = ResBrush("RedBrush", Brushes.Red);

        SummaryTilesGrid.Children.Clear();
        SummaryTilesGrid.Children.Add(BuildSummaryTile(
            "速率",
            $"↓{ProbeFormat.CompactRate(agg.NetDown)}",
            $"↑{ProbeFormat.CompactRate(agg.NetUp)}",
            accent,
            active == ChartMetric.Rate,
            () => _vm.SetAggregateChartMetric(ChartMetric.Rate)));
        SummaryTilesGrid.Children.Add(BuildSummaryTile(
            "CPU",
            string.Format(CultureInfo.InvariantCulture, "{0:0.0}%", agg.Cpu),
            "均值",
            agg.Cpu >= _vm.Settings.CpuWarnPct ? orange : purple,
            active == ChartMetric.Cpu,
            () => _vm.SetAggregateChartMetric(ChartMetric.Cpu)));
        SummaryTilesGrid.Children.Add(BuildSummaryTile(
            "延迟",
            agg.AvgLatencyMs is { } lat ? $"{(int)Math.Round(lat)}ms" : "—",
            "均值",
            cyan,
            active == ChartMetric.Latency,
            () => _vm.SetAggregateChartMetric(ChartMetric.Latency)));
        SummaryTilesGrid.Children.Add(BuildSummaryTile(
            "丢包",
            agg.AvgLossPct is { } loss ? string.Format(CultureInfo.InvariantCulture, "{0:0.0}%", loss) : "—",
            "均值",
            (agg.AvgLossPct ?? 0) >= 5 ? red : orange,
            active == ChartMetric.Loss,
            () => _vm.SetAggregateChartMetric(ChartMetric.Loss)));

        // Legend
        ChartLegendPanel.Children.Clear();
        var rangeLabel = _vm.Settings.ChartRange.ShortLabel();
        var sec = ResBrush("TextSecondaryBrush", Brushes.Gray);
        var tert = ResBrush("TextTertiaryBrush", Brushes.Gray);
        var rateSeries = _vm.AggregateChartSeries;
        var scalarSeries = _vm.AggregateScalarSeries;

        if (active == ChartMetric.Rate)
        {
            AddLegendDot(ChartLegendPanel, ResBrush("GreenBrush", Brushes.LimeGreen), "上行");
            AddLegendDot(ChartLegendPanel, accent, "下行");
            if (rateSeries.Count > 0)
            {
                var meanUp = rateSeries.Average(p => p.Up);
                var meanDown = rateSeries.Average(p => p.Down);
                ChartLegendPanel.Children.Add(new TextBlock
                {
                    Text = $"· {rangeLabel}均值 ↑{ProbeFormat.CompactRate(meanUp)} ↓{ProbeFormat.CompactRate(meanDown)}",
                    FontSize = 9,
                    Foreground = tert,
                    Margin = new Thickness(4, 0, 0, 0),
                    VerticalAlignment = VerticalAlignment.Center
                });
            }
        }
        else
        {
            string txt = active switch
            {
                ChartMetric.Latency => scalarSeries.Count > 0 ? $"{rangeLabel} 延迟均值 {(int)Math.Round(scalarSeries.Average(p => p.Value))} ms" : $"{rangeLabel} 延迟",
                ChartMetric.Loss => scalarSeries.Count > 0 ? string.Format(CultureInfo.InvariantCulture, "{0} 丢包均值 {1:0.0}%", rangeLabel, scalarSeries.Average(p => p.Value)) : $"{rangeLabel} 丢包",
                ChartMetric.Cpu => scalarSeries.Count > 0 ? string.Format(CultureInfo.InvariantCulture, "{0} CPU 均值 {1:0.0}%", rangeLabel, scalarSeries.Average(p => p.Value)) : $"{rangeLabel} CPU",
                _ => ""
            };
            ChartLegendPanel.Children.Add(new TextBlock { Text = txt, FontSize = 9.5, Foreground = sec, VerticalAlignment = VerticalAlignment.Center });
        }

        // Range Picker
        FleetRangePanel.Children.Clear();
        BuildRangePicker(FleetRangePanel, _vm.Settings.ChartRange, r => _vm.SetChartRange(r));

        FleetChart.UpdateData(
            active,
            _vm.Settings.ChartRange,
            rateSeries,
            scalarSeries,
            _vm.SharedChartMaxRate,
            _vm.Settings.CpuWarnPct,
            compact: false);
    }

    private Border BuildSummaryTile(string title, string value, string subtitle, Brush tint, bool selected, Action onClick)
    {
        var tintColor = (tint as SolidColorBrush)?.Color ?? Colors.DodgerBlue;
        var card = new Border
        {
            CornerRadius = new CornerRadius(8),
            Margin = new Thickness(2.5, 0, 2.5, 0),
            Padding = new Thickness(7, 5, 7, 5),
            Cursor = Cursors.Hand,
            Background = selected ? new SolidColorBrush(Color.FromArgb(36, tintColor.R, tintColor.G, tintColor.B)) : ResBrush("CardBgBrush", Brushes.Transparent),
            BorderBrush = selected ? new SolidColorBrush(Color.FromArgb(120, tintColor.R, tintColor.G, tintColor.B)) : ResBrush("CardBorderBrush", Brushes.Transparent),
            BorderThickness = new Thickness(1),
            ToolTip = $"点击在下方总览图表显示「{title}」曲线"
        };

        var stack = new StackPanel();
        var topRow = new Grid();
        topRow.Children.Add(new TextBlock
        {
            Text = title,
            FontSize = 9.5,
            FontWeight = selected ? FontWeights.SemiBold : FontWeights.Normal,
            Foreground = selected ? tint : ResBrush("TextSecondaryBrush", Brushes.Gray)
        });
        if (selected)
        {
            topRow.Children.Add(new Ellipse
            {
                Width = 4.5,
                Height = 4.5,
                Fill = tint,
                HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Center
            });
        }
        stack.Children.Add(topRow);
        stack.Children.Add(new TextBlock
        {
            Text = value,
            FontSize = 11,
            FontWeight = FontWeights.SemiBold,
            Foreground = selected ? ResBrush("TextPrimaryBrush", Brushes.White) : tint,
            TextTrimming = TextTrimming.CharacterEllipsis
        });
        stack.Children.Add(new TextBlock
        {
            Text = subtitle,
            FontSize = 9,
            Foreground = ResBrush("TextTertiaryBrush", Brushes.Gray),
            TextTrimming = TextTrimming.CharacterEllipsis
        });

        card.Child = stack;
        card.MouseLeftButtonUp += (_, _) => onClick();
        return card;
    }

    private void AddLegendDot(Panel panel, Brush color, string label)
    {
        panel.Children.Add(new Ellipse
        {
            Width = 5.5, Height = 5.5, Fill = color,
            VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(0, 0, 3, 0)
        });
        panel.Children.Add(new TextBlock
        {
            Text = label,
            FontSize = 9.5,
            Foreground = ResBrush("TextSecondaryBrush", Brushes.Gray),
            VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(0, 0, 6, 0)
        });
    }

    private void BuildRangePicker(Panel panel, ChartRange selected, Action<ChartRange> onSelect)
    {
        foreach (var r in ChartRangeExtensions.All)
        {
            var range = r;
            bool active = range == selected;
            var btn = new Border
            {
                CornerRadius = new CornerRadius(4),
                Padding = new Thickness(4.5, 1.5, 4.5, 1.5),
                Margin = new Thickness(1, 0, 0, 0),
                Cursor = Cursors.Hand,
                Background = active ? ResBrush("PillBgBrush", Brushes.Gray) : Brushes.Transparent,
                Child = new TextBlock
                {
                    Text = range.ShortLabel(),
                    FontSize = 9.5,
                    FontWeight = active ? FontWeights.SemiBold : FontWeights.Normal,
                    Foreground = active ? ResBrush("TextPrimaryBrush", Brushes.White) : ResBrush("TextSecondaryBrush", Brushes.Gray)
                }
            };
            btn.MouseLeftButtonUp += (_, _) => onSelect(range);
            panel.Children.Add(btn);
        }
    }

    private void RebuildNodeList()
    {
        double savedOffset = NodesScrollViewer.VerticalOffset;
        NodesListPanel.Children.Clear();

        var nodes = _vm.VisibleNodes;
        if (nodes.Count == 0)
        {
            var emptyStack = new StackPanel
            {
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 36, 0, 36)
            };
            emptyStack.Children.Add(new TextBlock
            {
                Text = string.IsNullOrWhiteSpace(_vm.Settings.BackendUrl)
                    ? "尚未配置探针后端地址"
                    : (_vm.HasActiveFilters ? "没有符合筛选条件的节点" : (_vm.Snapshot.Nodes.Count > 0 ? "所有节点已在设置中隐藏" : "暂无节点数据")),
                FontSize = 12,
                Foreground = ResBrush("TextSecondaryBrush", Brushes.Gray),
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 0, 0, 10)
            });

            if (_vm.HasActiveFilters)
            {
                var clearBtn = new Button { Content = "清除筛选条件", Style = (Style)FindResource("SecondaryFluentButton") };
                clearBtn.Click += (_, _) => { SearchBox.Text = ""; _vm.ClearFilters(); };
                emptyStack.Children.Add(clearBtn);
            }
            else if (string.IsNullOrWhiteSpace(_vm.Settings.BackendUrl))
            {
                var cfgBtn = new Button { Content = "前往配置探针", Style = (Style)FindResource("PrimaryFluentButton") };
                cfgBtn.Click += SettingsButton_Click;
                emptyStack.Children.Add(cfgBtn);
            }
            NodesListPanel.Children.Add(emptyStack);
            return;
        }

        foreach (var node in nodes)
        {
            NodesListPanel.Children.Add(BuildNodeCard(node));
        }
        NodesScrollViewer.ScrollToVerticalOffset(savedOffset);
    }

    private Border BuildNodeCard(NodeSnapshot node)
    {
        bool expanded = _vm.ExpandedNodeIds.Contains(node.Uuid);
        var card = new Border
        {
            CornerRadius = new CornerRadius(9),
            Margin = new Thickness(0, 0, 0, 6),
            Background = ResBrush(expanded ? "CardExpandedBrush" : "CardBgBrush", Brushes.Transparent),
            BorderBrush = ResBrush(expanded ? "CardStrongBorderBrush" : "CardBorderBrush", Brushes.Transparent),
            BorderThickness = new Thickness(1)
        };

        var outer = new StackPanel();

        // Header row
        var headerBorder = new Border { Padding = new Thickness(10, 7, 10, 7), Cursor = Cursors.Hand, Background = Brushes.Transparent };
        var headerGrid = new Grid();
        headerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        headerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        headerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        headerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        headerGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var dotBrush = !node.Online
            ? ResBrush("RedBrush", Brushes.Red)
            : (!node.HasMetrics
                ? ResBrush("TextSecondaryBrush", Brushes.Gray)
                : (node.CpuUsage >= _vm.Settings.CpuWarnPct || node.MemPct >= _vm.Settings.MemWarnPct
                    ? ResBrush("OrangeBrush", Brushes.Orange)
                    : ResBrush("GreenBrush", Brushes.LimeGreen)));

        var dot = new Ellipse { Width = 7, Height = 7, Fill = dotBrush, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 6, 0) };
        Grid.SetColumn(dot, 0);
        headerGrid.Children.Add(dot);

        // Clean region ISO badge (Windows doesn't render colored emoji flags in Segoe UI)
        var regionPill = new Border
        {
            CornerRadius = new CornerRadius(4),
            Background = ResBrush("PillBgBrush", Brushes.DimGray),
            Padding = new Thickness(4, 1, 4, 1),
            Margin = new Thickness(0, 0, 6, 0),
            VerticalAlignment = VerticalAlignment.Center,
            Child = new TextBlock
            {
                Text = ProbeFormat.RegionBadge(node.Region),
                FontSize = 9.5,
                FontWeight = FontWeights.SemiBold,
                Foreground = ResBrush("TextSecondaryBrush", Brushes.Gray)
            }
        };
        Grid.SetColumn(regionPill, 1);
        headerGrid.Children.Add(regionPill);

        var nameText = new TextBlock
        {
            Text = node.Name,
            FontSize = 12.5,
            FontWeight = FontWeights.Medium,
            Foreground = node.Online ? ResBrush("TextPrimaryBrush", Brushes.White) : ResBrush("TextSecondaryBrush", Brushes.Gray),
            TextTrimming = TextTrimming.CharacterEllipsis,
            VerticalAlignment = VerticalAlignment.Center
        };
        Grid.SetColumn(nameText, 2);
        headerGrid.Children.Add(nameText);

        var badgePanel = BuildTrailingBadge(node);
        badgePanel.Margin = new Thickness(6, 0, 6, 0);
        Grid.SetColumn(badgePanel, 3);
        headerGrid.Children.Add(badgePanel);

        var chevron = new TextBlock
        {
            Text = expanded ? "⌄" : "›",
            FontSize = 12,
            Foreground = ResBrush("TextTertiaryBrush", Brushes.Gray),
            VerticalAlignment = VerticalAlignment.Center
        };
        Grid.SetColumn(chevron, 4);
        headerGrid.Children.Add(chevron);

        headerBorder.Child = headerGrid;
        headerBorder.MouseLeftButtonUp += (_, _) => _vm.ToggleNodeExpanded(node.Uuid);
        outer.Children.Add(headerBorder);

        if (expanded)
        {
            outer.Children.Add(new Border { Height = 1, Margin = new Thickness(10, 0, 10, 0), Background = ResBrush("DividerBrush", Brushes.Gray) });
            outer.Children.Add(BuildExpandedNodeBody(node));
        }

        card.Child = outer;
        return card;
    }

    private StackPanel BuildTrailingBadge(NodeSnapshot node)
    {
        var panel = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
        if (!node.Online)
        {
            panel.Children.Add(MakePill("离线", ResBrush("RedBrush", Brushes.Red)));
            return panel;
        }
        if (!node.HasMetrics)
        {
            panel.Children.Add(MakePill("未上报", ResBrush("TextSecondaryBrush", Brushes.Gray)));
            return panel;
        }

        switch (_vm.EffectiveBadge)
        {
            case NodeBadge.Tags:
                foreach (var tag in node.Tags.Take(2))
                    panel.Children.Add(MakePill(tag, null));
                if (node.Tags.Count > 2)
                    panel.Children.Add(MakePill($"+{node.Tags.Count - 2}", null));
                break;
            case NodeBadge.Net:
                panel.Children.Add(MakePill($"↑{ProbeFormat.CompactRate(node.NetUp)}", ResBrush("GreenBrush", Brushes.LimeGreen)));
                panel.Children.Add(MakePill($"↓{ProbeFormat.CompactRate(node.NetDown)}", ResBrush("AccentBrush", Brushes.DodgerBlue)));
                break;
            case NodeBadge.Ping:
                if (node.LatencyMs is { } lat)
                {
                    var c = lat < 100 ? ResBrush("GreenBrush", Brushes.LimeGreen) : (lat < 200 ? ResBrush("OrangeBrush", Brushes.Orange) : ResBrush("RedBrush", Brushes.Red));
                    panel.Children.Add(MakePill($"{(int)Math.Round(lat)}ms", c));
                }
                else panel.Children.Add(MakePill("—", null));

                if (node.LossShare is { } ls)
                {
                    var c = ls == 0 ? ResBrush("GreenBrush", Brushes.LimeGreen) : (ls <= 0.05 ? ResBrush("OrangeBrush", Brushes.Orange) : ResBrush("RedBrush", Brushes.Red));
                    panel.Children.Add(MakePill(string.Format(CultureInfo.InvariantCulture, "{0:0.0}%", ls * 100), c));
                }
                break;
            case NodeBadge.Expiry:
                var days = ProbeFormat.RemainingDays(node.ExpiredAt);
                Brush? tint = days is <= 0 ? ResBrush("RedBrush", Brushes.Red) : (days is <= 7 ? ResBrush("OrangeBrush", Brushes.Orange) : null);
                panel.Children.Add(MakePill(ProbeFormat.ExpiryBadge(node.ExpiredAt), tint));
                break;
        }
        return panel;
    }

    private Border MakePill(string text, Brush? tint)
    {
        Color? c = (tint as SolidColorBrush)?.Color;
        return new Border
        {
            CornerRadius = new CornerRadius(9),
            Margin = new Thickness(3, 0, 0, 0),
            Padding = new Thickness(6, 1.5, 6, 1.5),
            Background = c is { } col ? new SolidColorBrush(Color.FromArgb(36, col.R, col.G, col.B)) : ResBrush("PillBgBrush", Brushes.DimGray),
            Child = new TextBlock
            {
                Text = text,
                FontSize = 9.5,
                FontWeight = FontWeights.Medium,
                Foreground = tint ?? ResBrush("TextSecondaryBrush", Brushes.Gray)
            }
        };
    }

    private FrameworkElement BuildExpandedNodeBody(NodeSnapshot node)
    {
        var body = new StackPanel { Margin = new Thickness(10, 8, 10, 9) };
        var accent = ResBrush("AccentBrush", Brushes.DodgerBlue);
        var purple = ResBrush("PurpleBrush", Brushes.MediumPurple);
        var cyan = ResBrush("CyanBrush", Brushes.DeepSkyBlue);
        var orange = ResBrush("OrangeBrush", Brushes.Orange);
        var red = ResBrush("RedBrush", Brushes.Red);
        var teal = ResBrush("TealBrush", Brushes.Teal);
        var indigo = ResBrush("IndigoBrush", Brushes.MediumSlateBlue);

        if (!node.Online || !node.HasMetrics)
        {
            body.Children.Add(new TextBlock
            {
                Text = node.Online ? "节点已连接，等待首次指标上报…" : "节点当前离线",
                FontSize = 11,
                Foreground = ResBrush("TextSecondaryBrush", Brushes.Gray)
            });
            if (node.TotalUp > 0 || node.TotalDown > 0)
            {
                body.Children.Add(MakeInfoCell("累计流量", $"↑{ProbeFormat.Bytes(node.TotalUp)}  ↓{ProbeFormat.Bytes(node.TotalDown)}", new Thickness(0, 6, 0, 0)));
            }
            return body;
        }

        var metric = _vm.GetNodeChartMetric(node.Uuid);
        var range = _vm.GetNodeChartRange(node.Uuid);

        // Progress bars (CPU bar is clickable -> CPU chart)
        var cpuColor = node.CpuUsage >= _vm.Settings.CpuWarnPct ? orange : purple;
        var cpuRow = BuildMetricBarRow(
            "CPU",
            string.Format(CultureInfo.InvariantCulture, "{0:0.0}%", node.CpuUsage),
            node.CpuUsage / 100.0,
            cpuColor,
            string.IsNullOrEmpty(node.LoadAvg) ? "点击查看 CPU 曲线" : $"负载 {node.LoadAvg}（点击查看 CPU 曲线）",
            selectable: true,
            selected: metric == ChartMetric.Cpu,
            onClick: () => _vm.SetNodeChartMetric(node.Uuid, ChartMetric.Cpu));
        body.Children.Add(cpuRow);

        body.Children.Add(BuildMetricBarRow(
            "内存",
            node.RamTotal > 0 ? $"{Math.Round(node.MemPct):0}%" : "—",
            node.MemPct / 100.0,
            node.MemPct >= _vm.Settings.MemWarnPct ? orange : accent,
            node.RamTotal > 0 ? $"{ProbeFormat.Bytes(node.RamUsed)} / {ProbeFormat.Bytes(node.RamTotal)}" : null));

        body.Children.Add(BuildMetricBarRow(
            "磁盘",
            node.DiskTotal > 0 ? $"{Math.Round(node.DiskPct):0}%" : "—",
            node.DiskPct / 100.0,
            node.DiskPct >= 90 ? red : teal,
            node.DiskTotal > 0 ? $"{ProbeFormat.Bytes(node.DiskUsed)} / {ProbeFormat.Bytes(node.DiskTotal)}" : null));

        if (node.TrafficLimit > 0)
        {
            body.Children.Add(BuildMetricBarRow(
                string.IsNullOrEmpty(node.TrafficPeriod) ? "流量" : $"{node.TrafficPeriod}流量",
                $"{Math.Round(node.TrafficPct):0}%",
                node.TrafficPct / 100.0,
                node.TrafficPct >= 90 ? red : (node.TrafficPct >= 75 ? orange : indigo),
                $"{ProbeFormat.Bytes(node.TrafficUsed)} / {ProbeFormat.Bytes(node.TrafficLimit)}"));
        }

        // Clickable Rate / Latency / Loss metric triggers
        var triggersGrid = new UniformGrid { Columns = 3, Margin = new Thickness(0, 6, 0, 7) };
        triggersGrid.Children.Add(BuildNodeTrigger(
            "实时速率",
            $"↑{ProbeFormat.CompactRate(node.NetUp)} ↓{ProbeFormat.CompactRate(node.NetDown)}",
            accent,
            metric == ChartMetric.Rate,
            () => _vm.SetNodeChartMetric(node.Uuid, ChartMetric.Rate)));
        triggersGrid.Children.Add(BuildNodeTrigger(
            "延迟",
            node.LatencyMs is { } lat ? $"{(int)Math.Round(lat)} ms" : "—",
            cyan,
            metric == ChartMetric.Latency,
            () => _vm.SetNodeChartMetric(node.Uuid, ChartMetric.Latency)));
        triggersGrid.Children.Add(BuildNodeTrigger(
            "丢包",
            node.LossShare is { } ls ? string.Format(CultureInfo.InvariantCulture, "{0:0.0}%", ls * 100) : "—",
            (node.LossShare ?? 0) >= 0.05 ? red : orange,
            metric == ChartMetric.Loss,
            () => _vm.SetNodeChartMetric(node.Uuid, ChartMetric.Loss)));
        body.Children.Add(triggersGrid);

        // 2-column specs
        var specsGrid = new UniformGrid { Columns = 2, Margin = new Thickness(2, 0, 2, 6) };
        specsGrid.Children.Add(MakeInfoCell("累计流量", $"↑{ProbeFormat.Bytes(node.TotalUp)}  ↓{ProbeFormat.Bytes(node.TotalDown)}", new Thickness(0, 0, 6, 4)));
        specsGrid.Children.Add(MakeInfoCell("运行时间", ProbeFormat.Uptime(node.UptimeSecs), new Thickness(0, 0, 0, 4)));
        specsGrid.Children.Add(MakeInfoCell("连接数", $"TCP {node.Tcp} · UDP {node.Udp}", new Thickness(0, 0, 6, 2)));
        if (!string.IsNullOrEmpty(node.ExpiredAt))
            specsGrid.Children.Add(MakeInfoCell("到期", $"{node.ExpiredAt} ({ProbeFormat.ExpiryBadge(node.ExpiredAt)})", new Thickness(0, 0, 0, 2)));
        else if (!string.IsNullOrEmpty(node.Os))
            specsGrid.Children.Add(MakeInfoCell("系统", string.IsNullOrEmpty(node.Arch) ? node.Os : $"{node.Os} ({node.Arch})", new Thickness(0, 0, 0, 2)));
        body.Children.Add(specsGrid);

        if (!string.IsNullOrEmpty(node.ExpiredAt) && !string.IsNullOrEmpty(node.Os))
        {
            body.Children.Add(MakeInfoCell("系统", string.IsNullOrEmpty(node.Arch) ? node.Os : $"{node.Os} ({node.Arch})", new Thickness(2, 0, 2, 6)));
        }

        // Carrier live RTT pills (click -> Latency chart)
        if (node.Probes.Count > 0)
        {
            var wrap = new WrapPanel { Margin = new Thickness(-3, 0, 0, 6) };
            foreach (var probe in node.Probes)
            {
                Brush tint;
                string label;
                if (probe.LatencyMs is { } ms)
                {
                    tint = ms < 100 ? ResBrush("GreenBrush", Brushes.LimeGreen) : (ms < 200 ? orange : red);
                    var lossNote = (probe.LossPct ?? 0) > 0 ? $" {Math.Round(probe.LossPct!.Value):0}%" : "";
                    label = $"{probe.Label} {(int)Math.Round(ms)}ms{lossNote}";
                }
                else
                {
                    tint = red;
                    label = $"{probe.Label} 超时";
                }
                var pill = MakePill(label, tint);
                pill.Margin = new Thickness(3, 2, 2, 2);
                pill.Cursor = Cursors.Hand;
                pill.ToolTip = "点击查看延迟曲线";
                pill.MouseLeftButtonUp += (_, _) => _vm.SetNodeChartMetric(node.Uuid, ChartMetric.Latency);
                wrap.Children.Add(pill);
            }
            body.Children.Add(wrap);
        }

        // 1-hour network quality bar
        if (_vm.PingRecords.TryGetValue(node.Uuid, out var pingData) && pingData.Points.Count > 0)
        {
            var qBar = new QualityBarControl { Margin = new Thickness(0, 0, 0, 7) };
            qBar.Update(pingData);
            qBar.LatencyClicked += () => _vm.SetNodeChartMetric(node.Uuid, ChartMetric.Latency);
            qBar.LossClicked += () => _vm.SetNodeChartMetric(node.Uuid, ChartMetric.Loss);
            body.Children.Add(qBar);
        }

        // Per-node chart header + independent 5m/15m/1h/6h/12h selector
        var chartHeader = new Grid { Margin = new Thickness(0, 0, 0, 4) };
        chartHeader.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        chartHeader.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var metricTitle = new TextBlock
        {
            Text = metric.FullLabel(),
            FontSize = 9.5,
            FontWeight = FontWeights.Medium,
            Foreground = ResBrush("TextSecondaryBrush", Brushes.Gray),
            VerticalAlignment = VerticalAlignment.Center
        };
        Grid.SetColumn(metricTitle, 0);
        chartHeader.Children.Add(metricTitle);

        var nodeRangePanel = new StackPanel { Orientation = Orientation.Horizontal };
        BuildRangePicker(nodeRangePanel, range, r => _vm.SetNodeChartRange(node.Uuid, r));
        Grid.SetColumn(nodeRangePanel, 1);
        chartHeader.Children.Add(nodeRangePanel);
        body.Children.Add(chartHeader);

        var rates = _vm.NodeChartSeries(node.Uuid, range);
        var scalars = _vm.NodeScalarSeries(node.Uuid, metric, range);
        var nodeChart = new MetricChartControl { Height = 62 };
        nodeChart.UpdateData(metric, range, rates, scalars, AppViewModel.NodeMaxRate(rates), _vm.Settings.CpuWarnPct, compact: true);
        body.Children.Add(nodeChart);

        return body;
    }

    private Border BuildMetricBarRow(
        string label, string valueText, double ratio, Brush tint, string? tooltip,
        bool selectable = false, bool selected = false, Action? onClick = null)
    {
        var tintColor = (tint as SolidColorBrush)?.Color ?? Colors.MediumPurple;
        var container = new Border
        {
            CornerRadius = new CornerRadius(5),
            Padding = new Thickness(4, 2.5, 4, 2.5),
            Margin = new Thickness(0, 0, 0, 2),
            Cursor = selectable ? Cursors.Hand : Cursors.Arrow,
            Background = selected ? new SolidColorBrush(Color.FromArgb(34, tintColor.R, tintColor.G, tintColor.B)) : Brushes.Transparent,
            BorderBrush = selected ? new SolidColorBrush(Color.FromArgb(100, tintColor.R, tintColor.G, tintColor.B)) : Brushes.Transparent,
            BorderThickness = new Thickness(selected ? 0.8 : 0),
            ToolTip = tooltip ?? $"{label} {valueText}"
        };

        var grid = new Grid();
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(48) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(40) });

        var lbl = new TextBlock { Text = label, FontSize = 10.5, Foreground = ResBrush("TextSecondaryBrush", Brushes.Gray), VerticalAlignment = VerticalAlignment.Center };
        Grid.SetColumn(lbl, 0);
        grid.Children.Add(lbl);

        double clamped = Math.Clamp(double.IsFinite(ratio) ? ratio : 0, 0, 1);
        var barTrack = new Grid { Height = 5.5, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(4, 0, 6, 0) };
        barTrack.Children.Add(new Border { CornerRadius = new CornerRadius(3), Background = ResBrush("PillBgBrush", Brushes.DimGray) });
        if (clamped > 0.001)
        {
            var fillGrid = new Grid();
            fillGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(clamped, GridUnitType.Star) });
            fillGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(Math.Max(0, 1.0 - clamped), GridUnitType.Star) });
            var fillBar = new Border { CornerRadius = new CornerRadius(3), Background = tint };
            Grid.SetColumn(fillBar, 0);
            fillGrid.Children.Add(fillBar);
            barTrack.Children.Add(fillGrid);
        }
        Grid.SetColumn(barTrack, 1);
        grid.Children.Add(barTrack);

        var val = new TextBlock
        {
            Text = valueText,
            FontSize = 10.5,
            FontWeight = FontWeights.Medium,
            Foreground = ResBrush("TextPrimaryBrush", Brushes.White),
            HorizontalAlignment = HorizontalAlignment.Right,
            VerticalAlignment = VerticalAlignment.Center
        };
        Grid.SetColumn(val, 2);
        grid.Children.Add(val);

        container.Child = grid;
        if (selectable && onClick is not null)
            container.MouseLeftButtonUp += (_, _) => onClick();
        return container;
    }

    private Border BuildNodeTrigger(string label, string value, Brush tint, bool selected, Action onClick)
    {
        var tintColor = (tint as SolidColorBrush)?.Color ?? Colors.DodgerBlue;
        var card = new Border
        {
            CornerRadius = new CornerRadius(6),
            Margin = new Thickness(2, 0, 2, 0),
            Padding = new Thickness(6, 4, 6, 4),
            Cursor = Cursors.Hand,
            Background = selected ? new SolidColorBrush(Color.FromArgb(36, tintColor.R, tintColor.G, tintColor.B)) : ResBrush("CardBgBrush", Brushes.Transparent),
            BorderBrush = selected ? new SolidColorBrush(Color.FromArgb(115, tintColor.R, tintColor.G, tintColor.B)) : ResBrush("CardBorderBrush", Brushes.Transparent),
            BorderThickness = new Thickness(0.9),
            ToolTip = $"点击在下方图表显示「{label}」"
        };

        var stack = new StackPanel();
        var top = new Grid();
        top.Children.Add(new TextBlock
        {
            Text = label,
            FontSize = 9.5,
            FontWeight = selected ? FontWeights.SemiBold : FontWeights.Normal,
            Foreground = selected ? tint : ResBrush("TextSecondaryBrush", Brushes.Gray)
        });
        if (selected)
        {
            top.Children.Add(new Ellipse { Width = 4, Height = 4, Fill = tint, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Center });
        }
        stack.Children.Add(top);
        stack.Children.Add(new TextBlock
        {
            Text = value,
            FontSize = 10,
            FontWeight = FontWeights.Medium,
            Foreground = selected ? ResBrush("TextPrimaryBrush", Brushes.White) : ResBrush("TextSecondaryBrush", Brushes.Gray),
            TextTrimming = TextTrimming.CharacterEllipsis
        });

        card.Child = stack;
        card.MouseLeftButtonUp += (_, _) => onClick();
        return card;
    }

    private StackPanel MakeInfoCell(string label, string value, Thickness margin)
    {
        var s = new StackPanel { Margin = margin };
        s.Children.Add(new TextBlock { Text = label, FontSize = 9.5, Foreground = ResBrush("TextTertiaryBrush", Brushes.Gray) });
        s.Children.Add(new TextBlock { Text = value, FontSize = 10.5, Foreground = ResBrush("TextSecondaryBrush", Brushes.Gray), TextTrimming = TextTrimming.CharacterEllipsis });
        return s;
    }
}
