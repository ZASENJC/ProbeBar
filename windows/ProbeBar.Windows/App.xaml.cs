using System.Windows;
using Microsoft.Win32;
using ProbeBar.Core;
using ProbeBar.Windows.Native;
using ProbeBar.Windows.ViewModels;
using ProbeBar.Windows.Windows;

namespace ProbeBar.Windows;

public partial class App : Application
{
    private const string MutexName = @"Local\ProbeBar_SingleInstance_Mutex_v1";
    private const string WakeEventName = @"Local\ProbeBar_WakeFlyout_Event_v1";

    private Mutex? _instanceMutex;
    private EventWaitHandle? _wakeEvent;
    private CancellationTokenSource? _wakeCts;

    private AppViewModel? _vm;
    private TrayIconController? _tray;
    private FlyoutWindow? _flyout;
    private SettingsWindow? _settingsWindow;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        _instanceMutex = new Mutex(true, MutexName, out bool isPrimary);
        if (!isPrimary)
        {
            try
            {
                using var ev = EventWaitHandle.OpenExisting(WakeEventName);
                ev.Set();
            }
            catch { }
            Shutdown();
            return;
        }

        _wakeEvent = new EventWaitHandle(false, EventResetMode.AutoReset, WakeEventName);
        _wakeCts = new CancellationTokenSource();
        _ = Task.Run(() => ListenForSecondInstance(_wakeCts.Token));

        _vm = new AppViewModel();
        _tray = new TrayIconController();
        _flyout = new FlyoutWindow(_vm);

        _vm.StateChanged += OnModelStateChanged;
        _vm.OpenSettingsRequested += ShowSettingsWindow;
        _vm.ResetFlyoutHeightRequested += () => _flyout?.ApplyStoredHeightAndPosition();

        _tray.LeftClicked += ToggleFlyout;
        _tray.RefreshRequested += () => _vm.ReconnectNow();
        _tray.OpenWebRequested += () => _vm.OpenWebDashboard();
        _tray.OpenSettingsRequested += ShowSettingsWindow;
        _tray.QuitRequested += QuitApp;

        SystemEvents.UserPreferenceChanged += OnSystemPreferenceChanged;

        _vm.Start();

        // On first launch with no backend URL configured, open Settings immediately so user gets instant feedback.
        if (string.IsNullOrWhiteSpace(_vm.Settings.BackendUrl))
        {
            ShowSettingsWindow();
        }
    }

    private void ListenForSecondInstance(CancellationToken ct)
    {
        while (!ct.IsCancellationRequested && _wakeEvent is not null)
        {
            if (_wakeEvent.WaitOne(500))
            {
                Dispatcher.BeginInvoke(() => _flyout?.ShowNearTray());
            }
        }
    }

    private void OnSystemPreferenceChanged(object sender, UserPreferenceChangedEventArgs e)
    {
        if (e.Category != UserPreferenceCategory.General || _vm is null) return;
        Dispatcher.BeginInvoke(() =>
        {
            if (_vm.Settings.Theme == ThemeMode.System)
                ThemeManager.Apply(ThemeMode.System);
            _tray?.UpdateIcon(_vm.TrayState, _vm.TrayTooltip);
        });
    }

    private void OnModelStateChanged()
    {
        if (_vm is null || _tray is null) return;
        _tray.UpdateIcon(_vm.TrayState, _vm.TrayTooltip);
    }

    private void ToggleFlyout()
    {
        if (_flyout is null) return;
        _flyout.ToggleNearTray();
    }

    private void ShowSettingsWindow()
    {
        if (_vm is null) return;
        _flyout?.Hide();

        if (_settingsWindow is null || !_settingsWindow.IsLoaded)
        {
            _settingsWindow = new SettingsWindow(_vm);
            _settingsWindow.Closed += (_, _) => _settingsWindow = null;
            _settingsWindow.Show();
        }
        else
        {
            if (_settingsWindow.WindowState == WindowState.Minimized)
                _settingsWindow.WindowState = WindowState.Normal;
            _settingsWindow.Activate();
        }
    }

    private void QuitApp()
    {
        SystemEvents.UserPreferenceChanged -= OnSystemPreferenceChanged;
        _wakeCts?.Cancel();
        _vm?.Stop();
        _tray?.Dispose();
        _settingsWindow?.Close();
        _flyout?.Close();
        _vm?.Dispose();
        _wakeEvent?.Dispose();
        _instanceMutex?.Dispose();
        Shutdown();
    }
}
