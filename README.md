<div align="center">

<img src="docs/assets/icon.png" width="88" height="88" alt="ProbeBar App Icon" />

# ProbeBar

**A pure native macOS & Windows tray VPS monitor — fast, lightweight, and zero WebView.**

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple&logoColor=white)](https://github.com/ZASENJC/ProbeBar/releases)
[![Windows 10/11](https://img.shields.io/badge/Windows-10%2F11-0078D4?style=flat-square&logo=windows&logoColor=white)](https://github.com/ZASENJC/ProbeBar/releases)
[![CI](https://img.shields.io/github/actions/workflow/status/ZASENJC/ProbeBar/ci.yml?style=flat-square&label=CI)](https://github.com/ZASENJC/ProbeBar/actions)
[![License: MIT](https://img.shields.io/badge/License-MIT-22C55E?style=flat-square)](LICENSE)

**English** · [简体中文](README.zh-CN.md)

<br />

<img src="docs/assets/preview-popover.png" width="840" alt="ProbeBar Menu Bar Popover — Dark & Light Mode" />

</div>

---

## Why ProbeBar?

No Electron, no WebView — built natively for each desktop platform:
- **macOS**: Pure **Swift 6 + SwiftUI + AppKit + Swift Charts** (~1.5 MB `.app` bundle, native **Liquid Glass** on macOS 26+).
- **Windows**: Pure **.NET 8 + WPF + Windows 11 Mica/Acrylic** (single-file portable `.exe`, no runtime install required).

Click the menu bar / system tray icon anytime to glance at live fleet metrics, per-node charts, and carrier latency without opening a browser tab.

## Highlights

- **Native Tray & Zero Clutter** — Monochrome monitor-cloud icon adapts automatically to light/dark wallpapers and taskbars. On macOS, optional 2-line monospaced live rates (`↑` / `↓`) appear beside the icon, and the Dock icon stays hidden (`LSUIElement`) unless Settings is open.
- **Click-to-Chart Telemetry** — Click any overview KPI tile (**Rate**, **CPU**, **Latency**, **Packet Loss**) or any metric inside an expanded server card to plot it immediately. Independent **`5m / 15m / 1h / 6h / 12h`** time windows for both fleet overview and individual servers.
- **Resizable Panel with Memory** — Drag the edge handle to resize panel height freely. Height is remembered automatically and clamped safely across displays (double-click to reset).
- **Rich Node Insights** — Search, country/region group filters, tag filters, multi-field sorting, pin-to-stay-open, CPU/Memory/Disk/Quota bars, carrier RTT badges, 1-hour network quality bar, uptime & expiry countdowns.
- **Local-First & Private** — Credentials stay strictly on your machine (`~/Library/Application Support/ProbeBar/settings.json` on macOS, `%APPDATA%\ProbeBar\settings.json` on Windows), with native Launch at Login.

## Supported Backends

Just paste your dashboard URL — ProbeBar auto-detects the backend type.

| Backend | Auth | Realtime & Fallback | History & Extras |
| :--- | :--- | :--- | :--- |
| [**CF-Server-Monitor**](https://github.com/huilang-me/CF-Server-Monitor) *(Recommended)* | Public / `X-App-Password` (Turnstile bypass) / Custom `User-Agent` | WebSocket (`/api/ws`) + DO Hibernation ping, auto HTTP fallback | Real `5m`–`12h` history (`/api/history/all`), carrier RTTs, monthly quota |
| [**Komari**](https://github.com/komari-monitor/komari) | Public / API Key | WebSocket & HTTP polling | Ping history, load & traffic stats |
| [**monitor-probe**](https://github.com/monitor-probe/monitor) | Public | WebSocket & HTTP polling | Ping history & node telemetry |

## Native Settings UI

macOS uses native `NavigationSplitView` + **Liquid Glass** (macOS 26+); Windows uses native **Windows 11 Mica/Acrylic** with automatic dark/light theme sync.

<div align="center">
  <img src="docs/assets/preview-settings.png" width="760" alt="ProbeBar Native Liquid Glass Settings" />
</div>

> **Tip for CF-Server-Monitor private sites:** Set an **App Password** (`X-App-Password`) in your CF-Server-Monitor dashboard and enter it in **Settings → Connection** — ProbeBar bypasses Cloudflare Turnstile cleanly without browser cookies.

## Download

Grab prebuilt binaries from [**GitHub Releases**](https://github.com/ZASENJC/ProbeBar/releases):

- **macOS (Universal · Apple Silicon & Intel, macOS 14+)**: `ProbeBar-*-macOS-universal.dmg` or `.zip`
  > Ad-hoc signed build. If Gatekeeper prompts on first launch, right-click `ProbeBar.app` → **Open**, or run `xattr -dr com.apple.quarantine /Applications/ProbeBar.app`.
- **Windows 10/11 (x64, portable)**: `ProbeBar-*-Windows-x64.exe` or `.zip` (self-contained, double-click to run)
- **Windows 11 (ARM64, portable)**: `ProbeBar-*-Windows-arm64.zip`

## Build from Source

### macOS (macOS 14+, Xcode / Swift 6)

```bash
git clone https://github.com/ZASENJC/ProbeBar.git
cd ProbeBar
swift test
./scripts/build-app.sh --universal --package
```

### Windows (Windows 10/11, .NET 8 SDK)

```powershell
git clone https://github.com/ZASENJC/ProbeBar.git
cd ProbeBar
dotnet test windows/ProbeBar.Core.Tests/ProbeBar.Core.Tests.csproj -c Release
dotnet publish windows/ProbeBar.Windows/ProbeBar.Windows.csproj `
  -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o dist/win-x64
```

## License

Released under the [MIT License](LICENSE).
