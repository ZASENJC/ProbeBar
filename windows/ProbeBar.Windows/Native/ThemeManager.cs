using Microsoft.Win32;
using ProbeBar.Core;
using WpfApplication = System.Windows.Application;

namespace ProbeBar.Windows.Native;

public static class ThemeManager
{
    public static bool IsDark { get; private set; } = true;
    public static event Action<bool>? ThemeChanged;

    public static bool IsSystemAppsDark()
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
            if (key?.GetValue("AppsUseLightTheme") is int val)
                return val == 0;
        }
        catch { }
        return true;
    }

    public static bool IsSystemTaskbarDark()
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
            if (key?.GetValue("SystemUsesLightTheme") is int val)
                return val == 0;
        }
        catch { }
        return true;
    }

    public static void Apply(ThemeMode mode)
    {
        bool dark = mode switch
        {
            ThemeMode.Light => false,
            ThemeMode.Dark => true,
            _ => IsSystemAppsDark()
        };
        IsDark = dark;

        var app = WpfApplication.Current;
        if (app is null) return;

        var uri = new Uri(dark ? "Themes/DarkTheme.xaml" : "Themes/LightTheme.xaml", UriKind.Relative);
        var dict = new System.Windows.ResourceDictionary { Source = uri };

        var merged = app.Resources.MergedDictionaries;
        for (int i = merged.Count - 1; i >= 0; i--)
        {
            var src = merged[i].Source?.OriginalString ?? "";
            if (src.Contains("DarkTheme.xaml", StringComparison.OrdinalIgnoreCase)
                || src.Contains("LightTheme.xaml", StringComparison.OrdinalIgnoreCase))
            {
                merged.RemoveAt(i);
            }
        }
        merged.Insert(0, dict);
        ThemeChanged?.Invoke(dark);
    }
}
