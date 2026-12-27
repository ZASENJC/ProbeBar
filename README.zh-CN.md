<div align="center">

<img src="docs/assets/icon.png" width="88" height="88" alt="ProbeBar 应用图标" />

# ProbeBar

**纯原生 macOS & Windows 状态栏 / 系统托盘 VPS 探针监控客户端 —— 轻巧、流畅、零 WebView。**

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple&logoColor=white)](https://github.com/ZASENJC/ProbeBar/releases)
[![Windows 10/11](https://img.shields.io/badge/Windows-10%2F11-0078D4?style=flat-square&logo=windows&logoColor=white)](https://github.com/ZASENJC/ProbeBar/releases)
[![CI](https://img.shields.io/github/actions/workflow/status/ZASENJC/ProbeBar/ci.yml?style=flat-square&label=CI)](https://github.com/ZASENJC/ProbeBar/actions)
[![License: MIT](https://img.shields.io/badge/License-MIT-22C55E?style=flat-square)](LICENSE)

[English](README.md) · **简体中文**

<br />

<img src="docs/assets/preview-popover.png" width="840" alt="ProbeBar 状态栏弹层预览 — 深色与浅色模式" />

</div>

---

## 为什么选择 ProbeBar？

拒绝 Electron 与 WebView，双平台均采用各自原生的现代技术栈独立构建：
- **macOS**：纯原生 **Swift 6 + SwiftUI + AppKit + Swift Charts**（应用包约 1.5 MB，macOS 26+ 支持原生 **Liquid Glass**）。
- **Windows**：纯原生 **.NET 8 + WPF + Windows 11 Mica/Acrylic**（单文件绿色便携 `.exe`，无需额外安装运行库）。

无需打开浏览器标签页，轻点顶部菜单栏或右下角系统托盘图标，即可随时查看全部 VPS 的实时状态、历史曲线与三网延迟。

## 核心特性

- **双端原生托盘体验** — 极简黑白云端监视器图标自动适配深浅色壁纸/任务栏；macOS 端支持菜单栏双行实时总速率（`↑` / `↓`）且不占程序坞（仅打开设置时显示 Dock 图标）。
- **点选即看图表** — 告别繁琐下拉菜单：直接点击总览卡片（**速率 / CPU / 延迟 / 丢包**）或任意展开节点中的对应指标即可切换曲线；总览与单机均独立支持 **`5m / 15m / 1h / 6h / 12h`** 历史时段。
- **窗口高度自由拉伸** — 拖动弹层边缘手柄即可自定义高度，自动记忆并按多屏工作区智能限位（双击手柄恢复默认高度）。
- **高效的节点管理** — 支持关键词搜索、地区/分组筛选、标签筛选、多维度排序与窗口置顶；展开即可查看 CPU / 内存 / 磁盘 / 月流量进度条、三网实时延迟、1 小时网络质量色块、运行时间与到期提醒。
- **本地隐私存储** — 配置仅保存在本机（macOS：`~/Library/Application Support/ProbeBar/settings.json`，Windows：`%APPDATA%\ProbeBar\settings.json`），支持系统原生开机自启。

## 支持的探针后端

填入你的探针面板地址，ProbeBar 会自动识别后端类型。

| 探针后端 | 鉴权与防护 | 实时推送与回退 | 历史曲线与扩展信息 |
| :--- | :--- | :--- | :--- |
| [**CF-Server-Monitor**](https://github.com/huilang-me/CF-Server-Monitor) *（推荐）* | 公开 / `X-App-Password`（自动绕过 Turnstile）/ 自定义 `User-Agent` | WebSocket (`/api/ws`) + DO Hibernation 保活，无 DO 自动回退 HTTP | 完整 `5m`–`12h` 历史 (`/api/history/all`)、三网延迟、月流量配额 |
| [**Komari**](https://github.com/komari-monitor/komari) | 公开 / API Key | WebSocket 实时推送与 HTTP 轮询 | Ping 延迟历史、负载与流量统计 |
| [**极简探针 (monitor-probe)**](https://github.com/monitor-probe/monitor) | 公开站点 | WebSocket 实时推送与 HTTP 轮询 | Ping 历史与节点实时指标 |

## 原生质感设置界面

macOS 采用原生 `NavigationSplitView` + **Liquid Glass**（macOS 26+）；Windows 采用原生 **Windows 11 Mica/Acrylic** 材质并自动跟随系统深浅色切换。

<div align="center">
  <img src="docs/assets/preview-settings.png" width="760" alt="ProbeBar 原生设置窗口" />
</div>

> **CF-Server-Monitor 私有站点提示**：在探针后台开启并设置 **App 访问口令**（`X-App-Password`），填入 **设置 → 连接** 后即可直连数据接口，自动跳过 Cloudflare Turnstile 验证。

## 下载预编译安装包

前往 [**GitHub Releases**](https://github.com/ZASENJC/ProbeBar/releases) 下载对应平台版本：

- **macOS（Universal · Apple Silicon & Intel，macOS 14+）**：`ProbeBar-*-macOS-universal.dmg` 或 `.zip`
  > 开源自签名版本，如首次打开提示“无法验证开发者”，右键 `ProbeBar.app` → **打开**，或在终端执行 `xattr -dr com.apple.quarantine /Applications/ProbeBar.app`。
- **Windows 10/11（x64 单文件绿色版）**：`ProbeBar-*-Windows-x64.exe` 或 `.zip`（内置运行库，双击即用）
- **Windows 11（ARM64 单文件绿色版）**：`ProbeBar-*-Windows-arm64.zip`

## 从源码构建

### macOS（macOS 14+，Xcode / Swift 6）

```bash
git clone https://github.com/ZASENJC/ProbeBar.git
cd ProbeBar
swift test
./scripts/build-app.sh --universal --package
```

### Windows（Windows 10/11，.NET 8 SDK）

```powershell
git clone https://github.com/ZASENJC/ProbeBar.git
cd ProbeBar
dotnet test windows/ProbeBar.Core.Tests/ProbeBar.Core.Tests.csproj -c Release
dotnet publish windows/ProbeBar.Windows/ProbeBar.Windows.csproj `
  -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o dist/win-x64
```

## 开源协议

基于 [MIT License](LICENSE) 开源。
