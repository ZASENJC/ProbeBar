import ProbeBarCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var selectedTab: SettingsTab? = .connection

    enum SettingsTab: String, CaseIterable, Identifiable, Hashable {
        case connection
        case display
        case nodes
        case about

        var id: String { rawValue }

        var title: String {
            switch self {
            case .connection: "连接"
            case .display: "显示与告警"
            case .nodes: "节点管理"
            case .about: "关于"
            }
        }

        var subtitle: String {
            switch self {
            case .connection: "配置探针服务地址、认证口令与请求参数"
            case .display: "自定义菜单栏速率、弹层行为与告警阈值"
            case .nodes: "选择要在状态栏弹层中展示的服务器节点"
            case .about: "ProbeBar 原生 macOS 菜单栏探针监控"
            }
        }

        var symbolName: String {
            switch self {
            case .connection: "network"
            case .display: "menubar.rectangle"
            case .nodes: "server.rack"
            case .about: "info.circle"
            }
        }

        var badgeColor: Color {
            switch self {
            case .connection: .blue
            case .display: .indigo
            case .nodes: .teal
            case .about: .secondary
            }
        }
    }

    private var activeTab: SettingsTab {
        selectedTab ?? .connection
    }

    var body: some View {
        NavigationSplitView {
            List(SettingsTab.allCases, selection: $selectedTab) { tab in
                HStack(spacing: 10) {
                    Image(systemName: tab.symbolName)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                .fill(tab.badgeColor.gradient)
                        )
                    Text(tab.title)
                        .font(.system(size: 13, weight: .medium))
                }
                .padding(.vertical, 3)
                .tag(tab)
            }
            .listStyle(.sidebar)
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(min: 170, ideal: 184, max: 210)
            .safeAreaInset(edge: .bottom) {
                sidebarStatusCapsule
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            }
        } detail: {
            VStack(spacing: 0) {
                detailHeader
                detailContent
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.ultraThinMaterial)
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 580, minHeight: 450)
    }

    // MARK: - Sidebar Live Status Capsule

    private var sidebarStatusCapsule: some View {
        let agg = model.aggregate
        let dotColor: Color = switch model.trayIconState.severity {
        case .ok: .green
        case .warn: .orange
        case .err, .down: .red
        }
        return HStack(spacing: 7) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.snapshot.backendOK ? (model.snapshot.provider?.label ?? "已连接") : "未连接")
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
                Text(model.snapshot.backendOK ? "在线 \(agg.online)/\(agg.total) · \(model.snapshot.transport.label)" : "等待配置或重连")
                    .font(.system(size: 9.5).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .probeGlassSurface(cornerRadius: 12)
    }

    // MARK: - Detail Header

    private var detailHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(activeTab.title)
                    .font(.title2.weight(.semibold))
                Text(activeTab.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if activeTab == .connection {
                Button {
                    model.commitSettingsNow()
                    model.runConnectionTest()
                } label: {
                    HStack(spacing: 5) {
                        if model.testStatus == .testing {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Image(systemName: "bolt.horizontal.fill")
                                .font(.system(size: 11))
                        }
                        Text("测试连接")
                    }
                }
                .probeGlassProminentButton()
                .disabled(
                    model.testStatus == .testing
                        || model.settings.backendURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var detailContent: some View {
        switch activeTab {
        case .connection:
            connectionTab
        case .display:
            displayTab
        case .nodes:
            nodesTab
        case .about:
            aboutTab
        }
    }

    // MARK: - Connection Tab

    private var connectionTab: some View {
        Form {
            Section {
                TextField("后端地址", text: $model.settings.backendURL, prompt: Text("https://status.example.com"))
                    .onChange(of: model.settings.backendURL) { _, _ in model.scheduleSaveSettings() }

                Picker("后端类型", selection: $model.settings.backendKind) {
                    ForEach(BackendKind.allCases) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                .onChange(of: model.settings.backendKind) { _, _ in model.commitSettingsNow() }

                if model.settings.backendKind != .monitor {
                    SecureField(credentialLabel, text: $model.settings.credential, prompt: Text(credentialPrompt))
                        .onChange(of: model.settings.credential) { _, _ in model.scheduleSaveSettings() }
                }

                if model.settings.backendKind == .cfsm || model.settings.backendKind == .auto {
                    TextField("自定义 User-Agent", text: $model.settings.customUserAgent, prompt: Text("可选，开启 Cloudflare 安全规则时填写"))
                        .onChange(of: model.settings.customUserAgent) { _, _ in model.scheduleSaveSettings() }
                }
            } header: {
                Text("探针服务")
            } footer: {
                Text(connectionHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("传输安全") {
                Toggle("允许自签名 TLS 证书", isOn: $model.settings.acceptInvalidCerts)
                    .onChange(of: model.settings.acceptInvalidCerts) { _, _ in model.commitSettingsNow() }
            }

            if model.testStatus != .idle {
                Section {
                    connectionTestBanner
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private var connectionTestBanner: some View {
        switch model.testStatus {
        case .idle:
            EmptyView()
        case .testing:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("正在探测探针接口与鉴权状态…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .probeGlassCapsule(tint: nil)
        case .success(let msg):
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text(msg)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .probeGlassCapsule(tint: .green.opacity(0.22))
        case .failure(let err):
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                Text(err)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .probeGlassCapsule(tint: .red.opacity(0.22))
        }
    }

    private var credentialLabel: String {
        switch model.settings.backendKind {
        case .cfsm: "App 访问口令"
        case .komari: "API Key"
        case .auto: "App 访问口令 / API Key"
        case .monitor: ""
        }
    }

    private var credentialPrompt: String {
        switch model.settings.backendKind {
        case .cfsm: "可选（后台 → 安全设置 → App 访问口令）"
        case .komari: "可选（私有站点或隐藏节点需填写）"
        case .auto: "可选（CFSM 填 App 口令 / Komari 填 API Key）"
        case .monitor: ""
        }
    }

    private var connectionHint: String {
        switch model.settings.backendKind {
        case .cfsm:
            "CF-Server-Monitor 公开站可直接留空；私有站点、查看隐藏服务器或开启 Turnstile 人机验证时，请填写后台「安全设置 → App 访问口令」。"
        case .komari:
            "Komari 公开站点留空即可使用 WebSocket 实时推送；私有站点或需展示隐藏节点时请填写 API Key。"
        case .monitor:
            "极简探针仅支持开启公开页、可匿名访问的站点。"
        case .auto:
            "自动检测依次识别 CF-Server-Monitor（/api/servers）、Komari 与极简探针（/api/nodes）。所有修改自动保存。"
        }
    }

    // MARK: - Display & Behavior Tab

    private var displayTab: some View {
        Form {
            Section("菜单栏与弹层") {
                Toggle("菜单栏显示实时上下行速率", isOn: $model.settings.showMenuBarText)
                    .onChange(of: model.settings.showMenuBarText) { _, _ in model.commitSettingsNow() }

                Toggle("弹层失焦后保持打开", isOn: $model.settings.keepPopoverOpen)
                    .onChange(of: model.settings.keepPopoverOpen) { _, _ in model.commitSettingsNow() }

                Picker("折叠行右侧徽章", selection: $model.settings.nodeBadge) {
                    ForEach(NodeBadge.allCases) { badge in
                        Text(badge.displayName).tag(badge)
                    }
                }
                .onChange(of: model.settings.nodeBadge) { _, _ in model.commitSettingsNow() }

                Picker("曲线默认时间窗口", selection: $model.settings.chartRange) {
                    ForEach(ChartRange.allCases) { range in
                        Text(range.displayName).tag(range)
                    }
                }
                .onChange(of: model.settings.chartRange) { _, _ in model.commitSettingsNow() }

                Picker("外观主题", selection: $model.settings.theme) {
                    ForEach(ThemeMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .onChange(of: model.settings.theme) { _, _ in model.commitSettingsNow() }

                HStack {
                    Text("弹层记忆高度")
                    Spacer()
                    Text("\(Int(model.settings.popoverHeight)) pt")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Button("恢复默认") {
                        model.resetPopoverHeight()
                    }
                    .probeGlassButton()
                    .controlSize(.small)
                    .disabled(Int(model.settings.popoverHeight) == Int(PopoverHeightBounds.defaultHeight))
                }
            }

            Section("轮询与告警阈值") {
                Stepper(
                    "刷新间隔：\(model.settings.pollIntervalSecs) 秒",
                    value: $model.settings.pollIntervalSecs,
                    in: 1...60
                )
                .onChange(of: model.settings.pollIntervalSecs) { _, _ in model.scheduleSaveSettings() }

                HStack {
                    Text("CPU 告警阈值")
                    Spacer()
                    Slider(value: $model.settings.cpuWarnPct, in: 30...100, step: 5)
                        .frame(width: 170)
                    Text("\(Int(model.settings.cpuWarnPct))%")
                        .font(.body.monospacedDigit())
                        .frame(width: 38, alignment: .trailing)
                }
                .onChange(of: model.settings.cpuWarnPct) { _, _ in model.scheduleSaveSettings() }

                HStack {
                    Text("内存告警阈值")
                    Spacer()
                    Slider(value: $model.settings.memWarnPct, in: 30...100, step: 5)
                        .frame(width: 170)
                    Text("\(Int(model.settings.memWarnPct))%")
                        .font(.body.monospacedDigit())
                        .frame(width: 38, alignment: .trailing)
                }
                .onChange(of: model.settings.memWarnPct) { _, _ in model.scheduleSaveSettings() }
            }

            Section("系统") {
                Toggle("登录 macOS 时自动启动", isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }
                ))
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    // MARK: - Nodes Tab

    private var nodesTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProbeGlassGroup {
                HStack(spacing: 8) {
                    Button {
                        model.refreshNodeOptions()
                    } label: {
                        Label("获取节点列表", systemImage: "arrow.clockwise")
                    }
                    .probeGlassProminentButton()
                    .disabled(
                        model.isLoadingNodes
                            || model.settings.backendURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )

                    Button("全选") {
                        model.showAllNodes()
                    }
                    .probeGlassButton()
                    .disabled(model.nodePickerOptions.isEmpty && model.settings.hiddenNodes.isEmpty)

                    Button("全部隐藏") {
                        model.hideAllListedNodes()
                    }
                    .probeGlassButton()
                    .disabled(model.nodePickerOptions.isEmpty)

                    Spacer()

                    if !model.nodePickerStatus.isEmpty {
                        Text(model.nodePickerStatus)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 22)

            if model.nodePickerOptions.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "server.rack")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text("尚未获取节点列表")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text("点击上方「获取节点列表」即可勾选需要在弹层中展示的服务器。")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .probeGlassSurface(cornerRadius: 14)
                .padding(.horizontal, 22)
            } else {
                List(model.nodePickerOptions) { option in
                    let isVisible = !model.settings.hiddenNodes.contains(option.uuid)
                    let liveNode = model.snapshot.nodes.first { $0.uuid == option.uuid }
                    HStack(spacing: 8) {
                        Toggle(isOn: Binding(
                            get: { isVisible },
                            set: { model.toggleNodeHidden(option.uuid, visible: $0) }
                        )) {
                            HStack(spacing: 8) {
                                if let live = liveNode {
                                    Circle()
                                        .fill(live.online ? Color.green : Color.red)
                                        .frame(width: 6.5, height: 6.5)
                                    Text(ProbeFormat.flagEmoji(for: live.region))
                                        .font(.system(size: 12))
                                }
                                Text(option.name)
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                ForEach(option.tags.prefix(3), id: \.self) { tag in
                                    Text(tag)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                                }
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                    .padding(.vertical, 2)
                }
                .scrollContentBackground(.hidden)
                .probeGlassSurface(cornerRadius: 14)
                .padding(.horizontal, 22)
            }

            Text("取消勾选仅在弹层列表中隐藏；菜单栏图标与总速率仍统计全部节点。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 22)
                .padding(.bottom, 16)
        }
    }

    // MARK: - About Tab

    private var aboutTab: some View {
        VStack(spacing: 16) {
            Spacer()

            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.88), lineWidth: 2.6)
                    .frame(width: 56, height: 40)
                Image(systemName: "cloud.fill")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(.primary)
            }
            .frame(width: 92, height: 92)
            .probeInteractiveGlassCard(cornerRadius: 24)

            VStack(spacing: 4) {
                Text("ProbeBar")
                    .font(.title.weight(.semibold))
                Text("版本 1.0.0")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Text("专为 macOS 打造的轻量原生状态栏 VPS 探针监控客户端，支持 CF-Server-Monitor、Komari 与极简探针。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)

            ProbeGlassGroup {
                HStack(spacing: 8) {
                    ForEach(["Swift 6", "SwiftUI", "Swift Charts", "Liquid Glass"], id: \.self) { badge in
                        Text(badge)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .probeGlassCapsule(tint: nil)
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    model.openWebDashboard()
                } label: {
                    Label("在浏览器打开当前面板", systemImage: "safari")
                }
                .probeGlassProminentButton()
                .disabled(model.settings.backendURL.isEmpty)
            }
            .padding(.top, 4)

            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - macOS 26+ Native Liquid Glass Modifiers (with macOS 14–25 fallback)

private struct ProbeGlassGroup<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: 10) {
                content()
            }
        } else {
            content()
        }
    }
}

private extension View {
    @ViewBuilder
    func probeGlassSurface(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self
                .background(shape.fill(.regularMaterial))
                .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75))
        }
    }

    @ViewBuilder
    func probeInteractiveGlassCard(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: shape)
        } else {
            self
                .background(shape.fill(.regularMaterial))
                .overlay(shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.75))
        }
    }

    @ViewBuilder
    func probeGlassCapsule(tint: Color?) -> some View {
        if #available(macOS 26.0, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint), in: Capsule())
            } else {
                self.glassEffect(.regular, in: Capsule())
            }
        } else {
            self
                .background(Capsule().fill(tint ?? Color.primary.opacity(0.06)))
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75))
        }
    }

    @ViewBuilder
    func probeGlassButton() -> some View {
        if #available(macOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    func probeGlassProminentButton() -> some View {
        if #available(macOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }
}
