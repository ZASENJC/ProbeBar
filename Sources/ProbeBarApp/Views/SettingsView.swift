import ProbeBarCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var selectedTab: SettingsTab = .connection

    enum SettingsTab: String, CaseIterable, Identifiable {
        case connection = "连接"
        case display = "显示"
        case nodes = "节点"
        case about = "关于"

        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $selectedTab) {
                ForEach(SettingsTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 10)

            switch selectedTab {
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
        .frame(minWidth: 480, minHeight: 460)
    }

    // MARK: - Connection Tab

    private var connectionTab: some View {
        Form {
            Section("探针服务") {
                TextField("后端地址", text: $model.settings.backendURL, prompt: Text("https://status.example.com"))
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: model.settings.backendURL) { _, _ in model.scheduleSaveSettings() }

                Picker("后端类型", selection: $model.settings.backendKind) {
                    ForEach(BackendKind.allCases) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                .onChange(of: model.settings.backendKind) { _, _ in model.commitSettingsNow() }

                if model.settings.backendKind != .monitor {
                    SecureField(credentialLabel, text: $model.settings.credential, prompt: Text(credentialPrompt))
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: model.settings.credential) { _, _ in model.scheduleSaveSettings() }
                }

                if model.settings.backendKind == .cfsm || model.settings.backendKind == .auto {
                    TextField("自定义 User-Agent", text: $model.settings.customUserAgent, prompt: Text("可选，开启 Cloudflare 安全规则时填写"))
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: model.settings.customUserAgent) { _, _ in model.scheduleSaveSettings() }
                }

                Toggle("允许自签名 TLS 证书", isOn: $model.settings.acceptInvalidCerts)
                    .onChange(of: model.settings.acceptInvalidCerts) { _, _ in model.commitSettingsNow() }
            }

            Section {
                HStack(spacing: 10) {
                    Button("测试连接") {
                        model.commitSettingsNow()
                        model.runConnectionTest()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.testStatus == .testing || model.settings.backendURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    switch model.testStatus {
                    case .idle:
                        EmptyView()
                    case .testing:
                        ProgressView()
                            .controlSize(.small)
                        Text("正在连接…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    case .success(let msg):
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(msg)
                            .font(.caption)
                            .foregroundStyle(.green)
                            .textSelection(.enabled)
                    case .failure(let err):
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.red)
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                    }
                }
            } footer: {
                Text(connectionHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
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
            "自动检测依次识别 CF-Server-Monitor（/api/servers）、Komari 与极简探针（/api/nodes）。改动会自动保存。"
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
    }

    // MARK: - Nodes Tab

    private var nodesTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button("获取节点列表") {
                    model.refreshNodeOptions()
                }
                .disabled(model.isLoadingNodes || model.settings.backendURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button("全选") {
                    model.showAllNodes()
                }
                .disabled(model.nodePickerOptions.isEmpty && model.settings.hiddenNodes.isEmpty)

                Button("全部隐藏") {
                    model.hideAllListedNodes()
                }
                .disabled(model.nodePickerOptions.isEmpty)

                Spacer()

                if !model.nodePickerStatus.isEmpty {
                    Text(model.nodePickerStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)

            if model.nodePickerOptions.isEmpty {
                VStack(spacing: 6) {
                    Spacer()
                    Text("尚未获取节点列表")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("点击上方「获取节点列表」即可勾选需要在弹层中展示的服务器。")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                List(model.nodePickerOptions) { option in
                    let isVisible = !model.settings.hiddenNodes.contains(option.uuid)
                    HStack {
                        Toggle(isOn: Binding(
                            get: { isVisible },
                            set: { model.toggleNodeHidden(option.uuid, visible: $0) }
                        )) {
                            HStack(spacing: 8) {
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
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 18)
            }

            Text("取消勾选仅在弹层列表中隐藏；菜单栏图标与总速率仍统计全部节点。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 18)
                .padding(.bottom, 14)
        }
    }

    // MARK: - About Tab

    private var aboutTab: some View {
        VStack(spacing: 14) {
            Spacer()
            ZStack {
                Image(systemName: "display")
                    .font(.system(size: 46, weight: .light))
                    .foregroundStyle(Color.accentColor)
                Image(systemName: "cloud.fill")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.green)
                    .offset(y: -5)
            }

            Text("ProbeBar")
                .font(.title2.weight(.semibold))

            Text("版本 1.0.0 · 原生 SwiftUI + AppKit + Swift Charts")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("专为 macOS 打造的轻量原生状态栏 VPS 探针监控客户端，支持 CF-Server-Monitor、Komari 与极简探针。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)

            HStack(spacing: 10) {
                Button("在浏览器打开当前面板") {
                    model.openWebDashboard()
                }
                .disabled(model.settings.backendURL.isEmpty)
            }
            .padding(.top, 4)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
