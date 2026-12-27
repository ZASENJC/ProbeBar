using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using ProbeBar.Core;

namespace ProbeBar.Windows.Native;

public sealed class TrayIconController : IDisposable
{
    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool DestroyIcon(nint hIcon);

    private readonly NotifyIcon _notifyIcon;
    private readonly ContextMenuStrip _menu;
    private Icon? _currentIcon;
    private StatusSeverity? _lastSeverity;
    private bool? _lastOfflineBadge;
    private bool? _lastTaskbarDark;

    public event Action? LeftClicked;
    public event Action? RefreshRequested;
    public event Action? OpenWebRequested;
    public event Action? OpenSettingsRequested;
    public event Action? QuitRequested;

    public TrayIconController()
    {
        _menu = new ContextMenuStrip();
        _menu.Items.Add("打开状态面板", null, (_, _) => LeftClicked?.Invoke());
        _menu.Items.Add("立即刷新", null, (_, _) => RefreshRequested?.Invoke());
        _menu.Items.Add("在浏览器打开面板", null, (_, _) => OpenWebRequested?.Invoke());
        _menu.Items.Add(new ToolStripSeparator());
        _menu.Items.Add("设置…", null, (_, _) => OpenSettingsRequested?.Invoke());
        _menu.Items.Add(new ToolStripSeparator());
        _menu.Items.Add("退出 ProbeBar", null, (_, _) => QuitRequested?.Invoke());

        _notifyIcon = new NotifyIcon
        {
            Visible = true,
            Text = "ProbeBar — 正在连接…",
            ContextMenuStrip = _menu
        };
        _notifyIcon.MouseUp += (_, e) =>
        {
            if (e.Button == MouseButtons.Left)
                LeftClicked?.Invoke();
        };

        UpdateIcon(new TrayIconState(StatusSeverity.Down, false), "ProbeBar — 未连接");
    }

    public void UpdateIcon(TrayIconState state, string tooltip)
    {
        bool taskbarDark = ThemeManager.IsSystemTaskbarDark();
        if (_lastSeverity != state.Severity || _lastOfflineBadge != state.HasOfflineBadge || _lastTaskbarDark != taskbarDark)
        {
            var next = CreateTrayIcon(state, taskbarDark);
            _notifyIcon.Icon = next;
            _currentIcon?.Dispose();
            _currentIcon = next;
            _lastSeverity = state.Severity;
            _lastOfflineBadge = state.HasOfflineBadge;
            _lastTaskbarDark = taskbarDark;
        }

        // NotifyIcon.Text is capped at 63 chars on Windows.
        var trimmed = tooltip.Length > 63 ? tooltip[..62] + "…" : tooltip;
        if (_notifyIcon.Text != trimmed)
            _notifyIcon.Text = trimmed;
    }

    private static Icon CreateTrayIcon(TrayIconState state, bool taskbarDark)
    {
        const int sz = 32;
        using var bmp = new Bitmap(sz, sz, System.Drawing.Imaging.PixelFormat.Format32bppArgb);
        using var g = Graphics.FromImage(bmp);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.Clear(Color.Transparent);

        var fg = taskbarDark ? Color.FromArgb(245, 255, 255, 255) : Color.FromArgb(240, 24, 24, 28);

        // Frameless rounded monitor outline (matches macOS menu bar icon)
        using var bezelPen = new Pen(fg, 2.3f);
        using var bezelPath = RoundedRect(new RectangleF(2.5f, 5.5f, 27f, 20f), 4.2f);
        g.DrawPath(bezelPen, bezelPath);

        // Centered cloud inside monitor
        using var cloudBrush = new SolidBrush(fg);
        g.FillEllipse(cloudBrush, 8.6f, 13.8f, 6.4f, 6.4f);
        g.FillEllipse(cloudBrush, 12.2f, 11.2f, 8.4f, 8.4f);
        g.FillEllipse(cloudBrush, 17.6f, 14.0f, 5.8f, 5.8f);
        g.FillRectangle(cloudBrush, 11.6f, 15.8f, 9.2f, 4.4f);

        // Subtle status badge dot when warn/err/down/partial-offline
        Color? badge = state.Severity switch
        {
            StatusSeverity.Err or StatusSeverity.Down => Color.FromArgb(244, 67, 54),
            StatusSeverity.Warn => Color.FromArgb(255, 159, 10),
            StatusSeverity.Ok when state.HasOfflineBadge => Color.FromArgb(255, 159, 10),
            _ => null
        };
        if (badge is { } dotColor)
        {
            using var ringBrush = new SolidBrush(taskbarDark ? Color.FromArgb(220, 20, 20, 24) : Color.FromArgb(220, 245, 245, 248));
            using var dotBrush = new SolidBrush(dotColor);
            g.FillEllipse(ringBrush, 21f, 20f, 10f, 10f);
            g.FillEllipse(dotBrush, 22.4f, 21.4f, 7.2f, 7.2f);
        }

        nint hIcon = bmp.GetHicon();
        try
        {
            using var temp = Icon.FromHandle(hIcon);
            return (Icon)temp.Clone();
        }
        finally
        {
            DestroyIcon(hIcon);
        }
    }

    private static GraphicsPath RoundedRect(RectangleF r, float radius)
    {
        float d = radius * 2f;
        var path = new GraphicsPath();
        path.AddArc(r.X, r.Y, d, d, 180, 90);
        path.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        path.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        path.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        path.CloseFigure();
        return path;
    }

    public void Dispose()
    {
        _notifyIcon.Visible = false;
        _notifyIcon.Dispose();
        _menu.Dispose();
        _currentIcon?.Dispose();
    }
}
