using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;
using ProbeBar.Core;
using ProbeBar.Windows.Native;
using ProbeBar.Windows.ViewModels;

namespace ProbeBar.Windows.Windows;

public partial class SettingsWindow : Window
{
    private readonly AppViewModel _vm;
    private bool _hydrating;
    private int _activeTab;

    public SettingsWindow(AppViewModel vm)
    {
        InitializeComponent();
        _vm = vm;

        PopulateCombos();
        HydrateFields();
        SwitchTab(0);
        UpdateLiveSidebarAndNodes();

        _vm.StateChanged += UpdateLiveSidebarAndNodes;
        ThemeManager.ThemeChanged += OnThemeChanged;
        SourceInitialized += (_, _) => ApplyDwm();
        Closed += (_, _) =>
        {
            _vm.StateChanged -= UpdateLiveSidebarAndNodes;
            ThemeManager.ThemeChanged -= OnThemeChanged;
        };
    }

    private void OnThemeChanged(bool isDark) => ApplyDwm();

    private void ApplyDwm()
    {
        bool micaApplied = DwmBackdrop.Apply(this, ThemeManager.IsDark, useAcrylic: false);
        RootSurface.Background = (Brush)(TryFindResource(micaApplied ? "WindowOverlayBrush" : "WindowFallbackBrush")
                                         ?? Brushes.Transparent);
    }

    private void PopulateCombos()
    {
        _hydrating = true;
        BackendKindCombo.ItemsSource = Enum.GetValues<BackendKind>()
            .Select(k => new ComboItem<BackendKind>(k, k.DisplayName())).ToList();
        BackendKindCombo.DisplayMemberPath = "Label";
        BackendKindCombo.SelectedValuePath = "Value";

        NodeBadgeCombo.ItemsSource = Enum.GetValues<NodeBadge>()
            .Select(b => new ComboItem<NodeBadge>(b, b.DisplayName())).ToList();
        NodeBadgeCombo.DisplayMemberPath = "Label";
        NodeBadgeCombo.SelectedValuePath = "Value";

        ChartRangeCombo.ItemsSource = ChartRangeExtensions.All
            .Select(r => new ComboItem<ChartRange>(r, r.DisplayName())).ToList();
        ChartRangeCombo.DisplayMemberPath = "Label";
        ChartRangeCombo.SelectedValuePath = "Value";

        ThemeCombo.ItemsSource = Enum.GetValues<ThemeMode>()
            .Select(t => new ComboItem<ThemeMode>(t, t.DisplayName())).ToList();
        ThemeCombo.DisplayMemberPath = "Label";
        ThemeCombo.SelectedValuePath = "Value";
        _hydrating = false;
    }

    private void HydrateFields()
    {
        _hydrating = true;
        var s = _vm.Settings;
        BackendUrlBox.Text = s.BackendUrl;
        BackendKindCombo.SelectedValue = s.BackendKind;
        CredentialBox.Password = s.Credential;
        UserAgentBox.Text = s.CustomUserAgent;
        AcceptInvalidCertsCheck.IsChecked = s.AcceptInvalidCerts;

        KeepPopoverOpenCheck.IsChecked = s.KeepPopoverOpen;
        NodeBadgeCombo.SelectedValue = s.NodeBadge;
        ChartRangeCombo.SelectedValue = s.ChartRange;
        ThemeCombo.SelectedValue = s.Theme;
        SavedHeightText.Text = $"{(int)Math.Round(s.PopoverHeight)} px";

        PollSlider.Value = s.PollIntervalSecs;
        PollValueText.Text = $"{s.PollIntervalSecs} 秒";
        CpuWarnSlider.Value = s.CpuWarnPct;
        CpuWarnValueText.Text = $"{(int)Math.Round(s.CpuWarnPct)}%";
        MemWarnSlider.Value = s.MemWarnPct;
        MemWarnValueText.Text = $"{(int)Math.Round(s.MemWarnPct)}%";
        LaunchStartupCheck.IsChecked = _vm.GetLaunchAtStartup();

        UpdateConnectionHints();
        _hydrating = false;
    }

    private void UpdateConnectionHints()
    {
        var kind = _vm.Settings.BackendKind;
        CredentialRow.Visibility = kind == BackendKind.Monitor ? Visibility.Collapsed : Visibility.Visible;
        UserAgentRow.Visibility = kind is BackendKind.Cfsm or BackendKind.Auto ? Visibility.Visible : Visibility.Collapsed;

        CredentialLabelText.Text = kind switch
        {
            BackendKind.Cfsm => "App 访问口令",
            BackendKind.Komari => "API Key",
            _ => "App 访问口令 / API Key"
        };
        ConnectionHintText.Text = kind switch
        {
            BackendKind.Cfsm => "CF-Server-Monitor 公开站可留空；私有站点、查看隐藏服务器或开启 Turnstile 时请填写后台「安全设置 → App 访问口令」。",
            BackendKind.Komari => "Komari 公开站点留空即可使用 WebSocket 实时推送；私有站点请填写 API Key。",
            BackendKind.Monitor => "极简探针仅支持开启公开页、可匿名访问的站点。",
            _ => "自动检测依次识别 CF-Server-Monitor（/api/servers）、Komari 与极简探针（/api/nodes）。所有修改自动保存。"
        };
    }

    private void NavButton_Click(object sender, RoutedEventArgs e)
    {
        if (sender is Button btn && int.TryParse(btn.Tag?.ToString(), out int idx))
            SwitchTab(idx);
    }

    private void SwitchTab(int idx)
    {
        _activeTab = idx;
        TabConnection.Visibility = idx == 0 ? Visibility.Visible : Visibility.Collapsed;
        TabDisplay.Visibility = idx == 1 ? Visibility.Visible : Visibility.Collapsed;
        TabNodes.Visibility = idx == 2 ? Visibility.Visible : Visibility.Collapsed;
        TabAbout.Visibility = idx == 3 ? Visibility.Visible : Visibility.Collapsed;

        Button[] navButtons = [NavConnectionBtn, NavDisplayBtn, NavNodesBtn, NavAboutBtn];
        for (int i = 0; i < navButtons.Length; i++)
        {
            navButtons[i].Background = i == idx
                ? (TryFindResource("AccentSoftBrush") as Brush ?? Brushes.DodgerBlue)
                : Brushes.Transparent;
            navButtons[i].BorderBrush = i == idx
                ? (TryFindResource("AccentBorderBrush") as Brush ?? Brushes.DodgerBlue)
                : Brushes.Transparent;
        }

        (string Title, string Sub) meta = idx switch
        {
            0 => ("连接", "配置探针服务地址与鉴权口令"),
            1 => ("显示与告警", "自定义托盘、弹层与告警阈值"),
            2 => ("节点管理", "选择要在状态栏弹层中显示的节点"),
            _ => ("关于", "ProbeBar 原生双端状态栏探针监控")
        };
        PageTitleText.Text = meta.Title;
        PageSubtitleText.Text = meta.Sub;

        RebuildToolbar();
    }

    private void RebuildToolbar()
    {
        ToolbarPanel.Children.Clear();
        if (_activeTab == 0)
        {
            var testBtn = new Button { Content = "测试连接", Style = (Style)FindResource("PrimaryFluentButton") };
            testBtn.Click += async (_, _) => await RunTestConnectionAsync(testBtn);
            ToolbarPanel.Children.Add(testBtn);
        }
        else if (_activeTab == 1)
        {
            var refreshBtn = new Button { Content = "刷新数据", Style = (Style)FindResource("SecondaryFluentButton") };
            refreshBtn.Click += (_, _) => _vm.ReconnectNow();
            ToolbarPanel.Children.Add(refreshBtn);
        }
        else if (_activeTab == 2)
        {
            var fetchBtn = new Button { Content = "获取列表", Style = (Style)FindResource("PrimaryFluentButton"), Margin = new Thickness(0, 0, 6, 0) };
            fetchBtn.Click += async (_, _) =>
            {
                fetchBtn.IsEnabled = false;
                await _vm.RefreshNodeOptionsAsync();
                fetchBtn.IsEnabled = true;
            };
            var allBtn = new Button { Content = "全选", Style = (Style)FindResource("SecondaryFluentButton"), Margin = new Thickness(0, 0, 6, 0) };
            allBtn.Click += (_, _) => _vm.ShowAllNodes();
            var hideBtn = new Button { Content = "全部隐藏", Style = (Style)FindResource("SecondaryFluentButton") };
            hideBtn.Click += (_, _) => _vm.HideAllListedNodes();

            ToolbarPanel.Children.Add(fetchBtn);
            ToolbarPanel.Children.Add(allBtn);
            ToolbarPanel.Children.Add(hideBtn);
        }
        else if (_activeTab == 3)
        {
            var webBtn = new Button { Content = "打开网页", Style = (Style)FindResource("SecondaryFluentButton") };
            webBtn.Click += OpenWeb_Click;
            ToolbarPanel.Children.Add(webBtn);
        }
    }

    private async Task RunTestConnectionAsync(Button btn)
    {
        _vm.CommitSettingsNow();
        btn.IsEnabled = false;
        btn.Content = "测试中…";
        TestResultBanner.Visibility = Visibility.Visible;
        TestResultBanner.Background = TryFindResource("CardBgBrush") as Brush ?? Brushes.Transparent;
        TestResultBanner.BorderBrush = TryFindResource("CardBorderBrush") as Brush ?? Brushes.Gray;
        TestResultText.Text = "正在探测探针接口与鉴权状态…";

        var (ok, message) = await _vm.TestConnectionAsync();
        btn.IsEnabled = true;
        btn.Content = "测试连接";
        TestResultBanner.Background = ok
            ? new SolidColorBrush(Color.FromArgb(44, 52, 211, 153))
            : new SolidColorBrush(Color.FromArgb(44, 248, 113, 113));
        TestResultBanner.BorderBrush = ok
            ? new SolidColorBrush(Color.FromArgb(110, 52, 211, 153))
            : new SolidColorBrush(Color.FromArgb(110, 248, 113, 113));
        TestResultText.Text = message;
    }

    private void UpdateLiveSidebarAndNodes()
    {
        var snap = _vm.Snapshot;
        var agg = _vm.Aggregate;
        SidebarStatusDot.Fill = _vm.TrayState.Severity switch
        {
            StatusSeverity.Ok => TryFindResource("GreenBrush") as Brush ?? Brushes.LimeGreen,
            StatusSeverity.Warn => TryFindResource("OrangeBrush") as Brush ?? Brushes.Orange,
            _ => TryFindResource("RedBrush") as Brush ?? Brushes.Red
        };
        SidebarStatusTitle.Text = snap.BackendOk ? (snap.Provider?.Label() ?? "已连接") : "未连接";
        SidebarStatusSub.Text = snap.BackendOk ? $"在线 {agg.Online}/{agg.Total} · {snap.Transport.Label()}" : "等待配置";
        SavedHeightText.Text = $"{(int)Math.Round(_vm.Settings.PopoverHeight)} px";
        NodesPickerStatusText.Text = _vm.NodePickerStatus;

        NodesChecklistPanel.Children.Clear();
        if (_vm.NodePickerOptions.Count == 0)
        {
            NodesChecklistPanel.Children.Add(new TextBlock
            {
                Text = "尚未获取节点列表，请点击右上角「获取列表」加载服务器。",
                FontSize = 12,
                Foreground = TryFindResource("TextSecondaryBrush") as Brush ?? Brushes.Gray,
                Margin = new Thickness(4, 18, 4, 18),
                HorizontalAlignment = HorizontalAlignment.Center
            });
            return;
        }

        var hidden = new HashSet<string>(_vm.Settings.HiddenNodes, StringComparer.Ordinal);
        foreach (var opt in _vm.NodePickerOptions)
        {
            var uuid = opt.Uuid;
            var live = snap.Nodes.FirstOrDefault(n => n.Uuid == uuid);
            var row = new Grid { Margin = new Thickness(0, 4, 0, 4) };
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            var cb = new CheckBox
            {
                IsChecked = !hidden.Contains(uuid),
                VerticalAlignment = VerticalAlignment.Center,
                Margin = new Thickness(0, 0, 8, 0)
            };
            cb.Checked += (_, _) => _vm.SetNodeVisible(uuid, true);
            cb.Unchecked += (_, _) => _vm.SetNodeVisible(uuid, false);
            Grid.SetColumn(cb, 0);
            row.Children.Add(cb);

            var labelStack = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center };
            if (live is not null)
            {
                labelStack.Children.Add(new Ellipse
                {
                    Width = 6.5, Height = 6.5,
                    Fill = live.Online ? (TryFindResource("GreenBrush") as Brush ?? Brushes.LimeGreen) : (TryFindResource("RedBrush") as Brush ?? Brushes.Red),
                    VerticalAlignment = VerticalAlignment.Center,
                    Margin = new Thickness(0, 0, 6, 0)
                });
            }
            labelStack.Children.Add(new TextBlock
            {
                Text = opt.Name,
                FontSize = 12,
                Foreground = TryFindResource("TextPrimaryBrush") as Brush ?? Brushes.White,
                VerticalAlignment = VerticalAlignment.Center
            });
            Grid.SetColumn(labelStack, 1);
            row.Children.Add(labelStack);

            NodesChecklistPanel.Children.Add(row);
        }
    }

    // MARK: - Form Handlers

    private void ConnectionField_Changed(object sender, TextChangedEventArgs e)
    {
        if (_hydrating) return;
        _vm.Settings.BackendUrl = BackendUrlBox.Text;
        _vm.Settings.CustomUserAgent = UserAgentBox.Text;
        _vm.ScheduleSaveSettings();
    }

    private void CredentialBox_PasswordChanged(object sender, RoutedEventArgs e)
    {
        if (_hydrating) return;
        _vm.Settings.Credential = CredentialBox.Password;
        _vm.ScheduleSaveSettings();
    }

    private void BackendKindCombo_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_hydrating || BackendKindCombo.SelectedValue is not BackendKind kind) return;
        _vm.Settings.BackendKind = kind;
        UpdateConnectionHints();
        _vm.CommitSettingsNow();
    }

    private void ToggleSetting_Changed(object sender, RoutedEventArgs e)
    {
        if (_hydrating) return;
        _vm.Settings.AcceptInvalidCerts = AcceptInvalidCertsCheck.IsChecked == true;
        _vm.Settings.KeepPopoverOpen = KeepPopoverOpenCheck.IsChecked == true;
        _vm.CommitSettingsNow();
    }

    private void DisplayCombo_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_hydrating) return;
        if (NodeBadgeCombo.SelectedValue is NodeBadge badge) _vm.Settings.NodeBadge = badge;
        if (ChartRangeCombo.SelectedValue is ChartRange range) _vm.Settings.ChartRange = range;
        if (ThemeCombo.SelectedValue is ThemeMode theme) _vm.Settings.Theme = theme;
        _vm.CommitSettingsNow();
    }

    private void SliderSetting_ValueChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        if (_hydrating || PollValueText is null || CpuWarnValueText is null || MemWarnValueText is null) return;
        _vm.Settings.PollIntervalSecs = (int)Math.Round(PollSlider.Value);
        _vm.Settings.CpuWarnPct = Math.Round(CpuWarnSlider.Value);
        _vm.Settings.MemWarnPct = Math.Round(MemWarnSlider.Value);

        PollValueText.Text = $"{_vm.Settings.PollIntervalSecs} 秒";
        CpuWarnValueText.Text = $"{(int)_vm.Settings.CpuWarnPct}%";
        MemWarnValueText.Text = $"{(int)_vm.Settings.MemWarnPct}%";
        _vm.ScheduleSaveSettings();
    }

    private void ResetHeight_Click(object sender, RoutedEventArgs e) => _vm.ResetPopoverHeight();

    private void LaunchStartupCheck_Changed(object sender, RoutedEventArgs e)
    {
        if (_hydrating) return;
        _vm.SetLaunchAtStartup(LaunchStartupCheck.IsChecked == true);
    }

    private void OpenWeb_Click(object sender, RoutedEventArgs e) => _vm.OpenWebDashboard();

    private sealed record ComboItem<T>(T Value, string Label);
}
