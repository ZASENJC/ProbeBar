# ProbeBar

纯原生 macOS（Swift 6 + SwiftUI + AppKit + Swift Charts）状态栏 VPS 监控客户端。无 WebView，轻量常驻，点击顶部状态栏图标呼出原生 `NSPopover` 面板快速查看服务器实时状态。

## 支持探针后端

* **CF-Server-Monitor**（主推，原生完整适配）：支持公开/私有站点（`X-App-Password`）、Turnstile 自动绕过、自定义 `User-Agent`、WebSocket `/api/ws` 实时推送 + DO Hibernation 心跳保活（无 DO 自动回退 HTTP 轮询）、`latestReportUpdates` 合并、月流量配额及 1 小时三网/自定义节点延迟与丢包历史。
* **Komari**（`komari-monitor/komari`）：支持公开 WebSocket 实时拉取与 API Key 认证 HTTP 轮询、Ping 历史。
* **极简探针**（`monitor-probe/monitor`）：支持公开页 WebSocket 实时推送 / HTTP 轮询与 Ping 历史。
* **自动检测**：填入面板地址即可自动识别上述三种探针后端。

## 主要特性

* **原生菜单栏**：矢量 Template 图标（自动适配浅/深色壁纸）+ 可选双行等宽实时总速率（`↑` / `↓`），左键呼出原生 `NSPopover`，右键打开原生菜单。
* **Dock 图标智能隐藏**：`LSUIElement = true` 启动零闪烁；仅在打开设置窗口时显示 Dock 图标，关闭设置后自动切回 `.accessory` 隐藏 Dock 图标。
* **原生 SwiftUI 面板**：
  * `Swift Charts` 汇总与单机实时流量曲线（共享纵轴，支持 5m / 15m / 1h / 6h 切换）
  * 搜索、分组筛选（自动识别国家/地区码）、标签筛选、多维度升降序排序、置顶防自动收起
  * 展开查看 CPU / 内存 / 硬盘 / 流量额度进度条、实时与累计流量、TCP/UDP、运行时间、到期剩余、三网实时延迟及最近 1 小时 12 格网络质量色块
* **本地安全存储**：配置保存于 `~/Library/Application Support/ProbeBar/settings.json`（权限 `0600`），开机自启使用原生 `SMAppService`。

## 构建与测试

```bash
swift test
./scripts/build-app.sh
```

打包产物位于 `build/ProbeBar.app`。
