<div align="center">

<img src="docs/assets/icon.png" width="88" height="88" alt="ProbeBar 应用图标" />

# ProbeBar

**纯原生 macOS 状态栏 VPS 探针监控客户端 —— 轻巧、流畅、零 WebView。**

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple&logoColor=white)](https://github.com/ZASENJC/ProbeBar)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org)
[![UI: SwiftUI + Liquid Glass](https://img.shields.io/badge/UI-SwiftUI%20%2B%20Liquid%20Glass-0A84FF?style=flat-square)](https://github.com/ZASENJC/ProbeBar)
[![License: MIT](https://img.shields.io/badge/License-MIT-22C55E?style=flat-square)](LICENSE)

[English](README.md) · **简体中文**

<br />

<img src="docs/assets/preview-popover.png" width="840" alt="ProbeBar 状态栏弹层预览 — 深色与浅色模式" />

</div>

---

## 为什么选择 ProbeBar？

完全基于 **Swift 6**、**SwiftUI**、**AppKit** 与 **Swift Charts** 原生构建，无 Electron、无 WebView、零第三方依赖（应用包仅约 1.5 MB）。无需打开浏览器标签页，轻点顶部状态栏图标即可快速查看全部 VPS 的实时状态、历史走势与三网延迟。

## 核心特性

- **原生菜单栏体验** — 极简黑白监视器 Template 图标（自动适配浅/深色壁纸），支持可选双行等宽实时总速率（`↑` / `↓`）。左键呼出原生 `NSPopover`，右键呼出原生菜单。
- **不占程序坞** — 默认以 `LSUIElement` 静默常驻菜单栏；仅在打开设置窗口时显示 Dock 图标，关闭设置后自动隐藏。
- **点选即看图表** — 告别繁琐下拉菜单：直接点击总览卡片（**速率 / CPU / 延迟 / 丢包**）或任意展开节点中的对应指标，即可即时切换 `Swift Charts` 曲线；总览与单机均独立支持 **`5m / 15m / 1h / 6h / 12h`** 历史时段。
- **窗口高度自由拉伸** — 拖动弹层底部手柄即可自定义面板高度，自动记忆并按多屏工作区智能限位（双击手柄恢复默认高度）。
- **高效的节点管理** — 支持关键词搜索、地区/分组筛选、标签筛选、多维度排序与窗口置顶；展开即可查看 CPU / 内存 / 磁盘 / 月流量进度条、三网实时延迟、1 小时网络质量色块、运行时间与到期提醒，并支持原生系统告警通知。
- **本地加密级隐私** — 配置仅保存在本机 `~/Library/Application Support/ProbeBar/settings.json`（`0600` 权限），开机自启采用 macOS 原生 `SMAppService`。

## 支持的探针后端

填入你的探针面板地址，ProbeBar 会自动识别后端类型。

| 探针后端 | 鉴权与防护 | 实时推送与回退 | 历史曲线与扩展信息 |
| :--- | :--- | :--- | :--- |
| [**CF-Server-Monitor**](https://github.com/huilang-me/CF-Server-Monitor) *（推荐）* | 公开 / `X-App-Password`（自动绕过 Turnstile）/ 自定义 `User-Agent` | WebSocket (`/api/ws`) + DO Hibernation 保活，无 DO 自动回退 HTTP | 完整 `5m`–`12h` 历史 (`/api/history/all`)、三网延迟、月流量配额 |
| [**Komari**](https://github.com/komari-monitor/komari) | 公开 / API Key | WebSocket 实时推送与 HTTP 轮询 | Ping 延迟历史、负载与流量统计 |
| [**极简探针 (monitor-probe)**](https://github.com/monitor-probe/monitor) | 公开站点 | WebSocket 实时推送与 HTTP 轮询 | Ping 历史与节点实时指标 |

## 原生 Liquid Glass 设置界面

采用 macOS 原生 `NavigationSplitView` 悬浮毛玻璃侧栏与原生工具栏，在 macOS 26+ 呈现完整 **Liquid Glass** 视觉体验（macOS 14–15 自动优雅适配半透明材质）。

<div align="center">
  <img src="docs/assets/preview-settings.png" width="760" alt="ProbeBar 原生 Liquid Glass 设置窗口" />
</div>

> **CF-Server-Monitor 私有站点提示**：在探针后台开启并设置 **App 访问口令**（`X-App-Password`），填入 **设置 → 连接** 后即可直连数据接口，自动跳过 Cloudflare Turnstile 验证。

## 构建与安装

需要 **macOS 14+** 与 **Xcode（Swift 6）**。

```bash
git clone https://github.com/ZASENJC/ProbeBar.git
cd ProbeBar
./scripts/build-app.sh
cp -R build/ProbeBar.app /Applications/ && open /Applications/ProbeBar.app
```

运行单元测试：

```bash
swift test
```

## 开源协议

基于 [MIT License](LICENSE) 开源。
