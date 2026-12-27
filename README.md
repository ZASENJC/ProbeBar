<div align="center">

<img src="docs/assets/icon.png" width="88" height="88" alt="ProbeBar App Icon" />

# ProbeBar

**A pure native macOS menu bar VPS monitor — fast, lightweight, and zero WebView.**

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple&logoColor=white)](https://github.com/ZASENJC/ProbeBar)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org)
[![UI: SwiftUI + Liquid Glass](https://img.shields.io/badge/UI-SwiftUI%20%2B%20Liquid%20Glass-0A84FF?style=flat-square)](https://github.com/ZASENJC/ProbeBar)
[![License: MIT](https://img.shields.io/badge/License-MIT-22C55E?style=flat-square)](LICENSE)

**English** · [简体中文](README.zh-CN.md)

<br />

<img src="docs/assets/preview-popover.png" width="840" alt="ProbeBar Menu Bar Popover — Dark & Light Mode" />

</div>

---

## Why ProbeBar?

Built from scratch with **Swift 6**, **SwiftUI**, **AppKit**, and **Swift Charts** — no Electron, no WebView, and zero third-party packages (~1.5 MB `.app` bundle). Click the menu bar icon anytime to glance at live fleet metrics, per-node charts, and carrier latency without opening a browser tab.

## Highlights

- **Native Menu Bar Experience** — Monochrome Template icon that adapts automatically to light and dark wallpapers, paired with optional compact 2-line monospaced bandwidth rates (`↑` / `↓`). Left-click opens a native `NSPopover`; right-click opens a native menu.
- **Zero Dock Clutter** — Runs silently as a menu bar utility (`LSUIElement`). The Dock icon only appears while the Settings window is open and hides again automatically when closed.
- **Click-to-Chart Telemetry** — Click any overview KPI tile (**Rate**, **CPU**, **Latency**, **Packet Loss**) or any metric inside an expanded server card to plot it immediately with `Swift Charts`. Independent **`5m / 15m / 1h / 6h / 12h`** history ranges for both the fleet overview and each server.
- **Resizable & Remembered Height** — Drag the bottom handle to resize the popover freely. Height is remembered automatically and clamped safely across displays (double-click the handle to reset).
- **Rich Node Details** — Search, country/region group filters, tag filters, multi-field sorting, pin-to-stay-open, CPU/Memory/Disk/Quota bars, carrier RTT badges, 1-hour network quality bar, uptime & expiry countdowns, and native macOS alert notifications.
- **Local-First & Private** — All credentials stay on your Mac in `~/Library/Application Support/ProbeBar/settings.json` (`0600` permissions), with native `SMAppService` Launch at Login.

## Supported Backends

Just paste your dashboard URL — ProbeBar auto-detects the backend type.

| Backend | Auth | Realtime & Fallback | History & Extras |
| :--- | :--- | :--- | :--- |
| [**CF-Server-Monitor**](https://github.com/huilang-me/CF-Server-Monitor) *(Recommended)* | Public / `X-App-Password` (Turnstile bypass) / Custom `User-Agent` | WebSocket (`/api/ws`) + DO Hibernation ping, auto HTTP fallback | Real `5m`–`12h` history (`/api/history/all`), carrier RTTs, monthly quota |
| [**Komari**](https://github.com/komari-monitor/komari) | Public / API Key | WebSocket & HTTP polling | Ping history, load & traffic stats |
| [**monitor-probe**](https://github.com/monitor-probe/monitor) | Public | WebSocket & HTTP polling | Ping history & node telemetry |

## Native Liquid Glass Settings

Designed with native macOS `NavigationSplitView`, floating glass sidebar, and native Liquid Glass chrome on macOS 26+ (clean translucent materials on macOS 14–15).

<div align="center">
  <img src="docs/assets/preview-settings.png" width="760" alt="ProbeBar Native Liquid Glass Settings" />
</div>

> **Tip for CF-Server-Monitor private sites:** Set an **App Password** (`X-App-Password`) in your CF-Server-Monitor dashboard and enter it in **Settings → Connection** — ProbeBar bypasses Cloudflare Turnstile cleanly without browser cookies.

## Build & Install

Requires **macOS 14+** and **Xcode (Swift 6)**.

```bash
git clone https://github.com/ZASENJC/ProbeBar.git
cd ProbeBar
./scripts/build-app.sh
cp -R build/ProbeBar.app /Applications/ && open /Applications/ProbeBar.app
```

To run the unit test suite:

```bash
swift test
```

## License

Released under the [MIT License](LICENSE).
