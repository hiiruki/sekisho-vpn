import SSTPKit
import SwiftUI

/// Liquid Glass (macOS 26 and later) unless the classic look is chosen in Settings; older systems only have the classic one.
struct MainView: View {
    @AppStorage("classicLook") private var classic = false

    var body: some View {
        if #available(macOS 26, *), !classic { GlassView() } else { ContentView() }
    }
}

/// What the main window shows instead of the selected profile. The classic look has a window for the last two.
enum Pane: String { case log, history, diagnostics }

/// Profiles, the log, the session history and diagnostics in the sidebar, the selected one next to it, and the
/// connection in a glass bar floating below.
@available(macOS 26, *)
struct GlassView: View {
    @EnvironmentObject var vpn: VPNModel
    @AppStorage("pane") private var pane: Pane? // nil: the selected profile. The View menu sets it too

    private enum Item: Hashable { case profile(UUID), pane(Pane) }

    private var selection: Binding<Item?> {
        Binding(get: { pane.map(Item.pane) ?? .profile(vpn.selectedID) }, set: {
            switch $0 {
            case .profile(let id):
                pane = nil
                vpn.selectedID = id
            case .pane(let p): pane = p
            case nil: break
            }
        })
    }

    var body: some View {
        NavigationSplitView {
            List(selection: selection) {
                Section("Profiles") {
                    ForEach(vpn.profiles) { p in
                        row(p).tag(Item.profile(p.id))
                            .help(p.server)
                            .contextMenu { actions(p) }
                            // while connected another profile can be looked at, but not while connecting: a certificate
                            // prompt that follows is about the selected profile
                            .selectionDisabled(vpn.busy && vpn.status.state != .connected && p.id != vpn.selectedID)
                    }
                    .onMove { vpn.profiles.move(fromOffsets: $0, toOffset: $1) }
                }
                Section("Activity") {
                    Label("Log", systemImage: "text.alignleft").tag(Item.pane(.log))
                    Label("Session History", systemImage: "clock.arrow.circlepath").tag(Item.pane(.history))
                    Label("Diagnostics", systemImage: "stethoscope").tag(Item.pane(.diagnostics))
                }
            }
            .onChange(of: vpn.profiles.count) { old, new in if new > old { pane = nil } } // show the added profile
            .safeAreaBar(edge: .bottom) { SidebarFooter().padding(.horizontal, 16).padding(.vertical, 12) }
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 300)
            .toolbar {
                Button { vpn.addProfile() } label: { Label("Add profile", systemImage: "plus") }
                    .help("Add profile").disabled(vpn.busy)
            }
        } detail: {
            Group {
                switch pane {
                case .log: LogText().contentMargins(12, for: .scrollContent).navigationTitle("Log")
                case .history: HistoryTable().navigationTitle("Session History").navigationSubtitle(vpn.historySummary)
                case .diagnostics: DiagnosticsView().navigationTitle("Diagnostics")
                case nil: form.navigationTitle(vpn.current.name.isEmpty ? vpn.current.server : vpn.current.name)
                }
            }
            .safeAreaBar(edge: .bottom) { ConnectionBar().padding([.horizontal, .bottom], 12) }
            .scrollEdgeEffectStyle(.hard, for: .bottom) // fields scrolling under the glass must not blur into its text
            .toolbar { toolbar }
        }
        .frame(minWidth: 780, idealWidth: 820, minHeight: 520, idealHeight: 700)
    }

    private func row(_ p: Profile) -> some View {
        let running = vpn.busy && vpn.sessionProfile?.id == p.id
        let active = running && vpn.status.state == .connected
        let selected = pane == nil && p.id == vpn.selectedID
        return Label {
            VStack(alignment: .leading) {
                Text(p.name.isEmpty ? p.server : p.name)
                Group {
                    if active, let since = vpn.status.since {
                        ConnectedTime(since: since)
                    } else if running {
                        Text(vpn.statusLine)
                    } else if let last = vpn.sessions.first(where: { $0.profile == p.name }) { // newest first
                        TimelineView(.everyMinute) { _ in
                            Text("Last used \(Date(timeIntervalSince1970: last.end).formatted(.relative(presentation: .named)))")
                        }
                    } else if !p.name.isEmpty, !p.server.isEmpty {
                        Text(p.server)
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
        } icon: {
            Image(systemName: active ? "lock.shield.fill" : "lock.shield")
                .foregroundStyle(!active ? Color.secondary : selected ? Color.primary : Color.green) // green is unreadable on the selection
                .accessibilityLabel(active ? Text("Connected") : Text("Disconnected"))
        }
    }

    @ViewBuilder private func actions(_ p: Profile) -> some View {
        if vpn.busy, vpn.sessionProfile?.id == p.id {
            Button("Disconnect") { vpn.disconnect() }.disabled(vpn.status.state == .disconnecting)
        } else {
            Button(vpn.busy ? "Switch to This Profile" : "Connect") { vpn.switchTo(p.id) }
                .disabled(!vpn.canConnect(p) || (vpn.busy && vpn.status.state != .connected))
        }
        Divider()
        Button("Duplicate Profile") { vpn.duplicateProfile(p.id) }.disabled(vpn.busy)
        Button("Export Profile…") { vpn.exportProfile(p) }
        Button("Remove Profile…", role: .destructive) { vpn.removeProfile(p.id) }.disabled(vpn.busy || vpn.profiles.count < 2)
    }

    private var form: some View {
        let fields = ProfileForm(p: vpn.currentBinding, passwordSaved: vpn.savedPasswords.contains(vpn.selectedID))
        return Form {
            if vpn.status.state == .connected { Section { TrafficView() } }
            if let month = vpn.monthSummary {
                Section {
                    LabeledContent(vpn.monthIncomplete ? "This month (last 200 sessions)" : "This month") { month }
                }
            }
            Group {
                Section { fields.account }
                Section("Routing") { fields.routing }
                Section("Connection") { fields.connection }
                Section("Certificate") { fields.certificate }
            }
            .disabled(vpn.busy)
        }
        .formStyle(.grouped)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup {
            switch pane {
            case .log: LogButtons()
            case .history: HistoryButtons()
            case .diagnostics: EmptyView()
            case nil:
                Menu {
                    Button("Import Profile…") { vpn.importProfile() }
                    Button("Export Profile…") { vpn.exportProfile() }
                    Button("Duplicate Profile") { vpn.duplicateProfile(vpn.selectedID) }
                    Divider()
                    Button("Remove Profile…", role: .destructive) { vpn.removeProfile(vpn.selectedID) }.disabled(vpn.profiles.count < 2)
                } label: {
                    Label("Profile actions", systemImage: "ellipsis")
                }
                .help("Import, export, duplicate or remove a profile").disabled(vpn.busy)
            }
        }
        ToolbarSpacer(.fixed)
        ToolbarItem {
            SettingsLink { Label("Settings", systemImage: "gearshape") }.help("Settings")
        }
    }
}

/// An update that is waiting, and the network with what auto-connect makes of it.
@available(macOS 26, *)
private struct SidebarFooter: View {
    @EnvironmentObject var vpn: VPNModel
    @EnvironmentObject var updates: Updates

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let version = updates.available {
                Button { updates.check() } label: {
                    Label("Update to \(version)", systemImage: "arrow.down.circle").frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered).controlSize(.large)
            }
            SettingsLink {
                Label {
                    VStack(alignment: .leading) {
                        Text(vpn.networkName ?? String(localized: "No network"))
                        Text(autoConnect).font(.caption).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                } icon: {
                    Image(systemName: icon).foregroundStyle(.secondary).frame(width: 20)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Auto-connect settings")
        }
    }

    private var icon: String {
        guard vpn.networkName != nil else { return "network.slash" }
        return vpn.currentSSID != nil || vpn.wifiNameHidden ? "wifi" : "cable.connector"
    }

    private var autoConnect: LocalizedStringKey {
        guard vpn.autoConnectUntrusted else { return "Auto-connect off" }
        switch vpn.onTrustedNetwork {
        case true?: return "Trusted network"
        case false? where vpn.networkName != nil: return "Not trusted · auto-connect on"
        default: return "Auto-connect on"
        }
    }
}

/// Status, whatever needs attention, and the one button. Its buttons are plain ones: no glass on glass.
@available(macOS 26, *)
private struct ConnectionBar: View {
    @EnvironmentObject var vpn: VPNModel

    private var connected: Bool { vpn.status.state == .connected }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HelperNotice()
            KillSwitchPauseBanner()
            CertExpiryWarning()
            if !vpn.busy { ProfileProblem(p: vpn.current) }
            if let cert = vpn.shownStatus.untrustedCert, !vpn.busy { CertificatePrompt(sha256: cert) }

            HStack(spacing: 12) {
                if vpn.busy, !connected {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: connected ? "lock.shield.fill" : "lock.shield")
                        .font(.title2).foregroundStyle(connected ? Color.green : Color.secondary)
                        .accessibilityHidden(true) // the status line next to it says the same
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(vpn.shownStatus.profileName ?? vpn.current.name).font(.headline)
                    Text(vpn.statusLine).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .help(vpn.shownStatus.message)
                }
                if let ok = vpn.status.reachable, let host = vpn.sessionProfile?.healthCheck { HealthBadge(host: host, ok: ok) }
                Spacer()
                if vpn.busy {
                    Button("Disconnect") { vpn.disconnect() }.disabled(vpn.status.state == .disconnecting)
                } else {
                    // no .defaultAction: Return while typing in the form would connect
                    Button("Connect") { vpn.connect() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!vpn.canConnect)
                }
            }
            .controlSize(.large)
        }
        .padding(14)
        // without it, the notices are measured one letter wide for the minimum height, and push everything out of the window
        .frame(minWidth: 440)
        .glassEffect(in: .rect(cornerRadius: 22))
    }
}

struct SettingsView: View {
    let checkForUpdates: () -> Void
    @AppStorage("classicLook") private var classic = false

    var body: some View {
        Form {
            if #available(macOS 26, *) {
                Section {
                    Picker("Appearance", selection: $classic) {
                        Text("Liquid Glass").tag(false)
                        Text("Classic").tag(true)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("Classic shows everything in one window.").foregroundStyle(.secondary)
                }
            }
            Section("General") {
                StartupToggles()
                LabeledContent("Shortcut to connect or disconnect from any app") { ShortcutRecorder() }
            }
            Section("Auto-connect") { AutoConnectOptions() }
            Section("About") {
                HStack(spacing: 12) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 52, height: 52).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "Sekisho").font(.headline)
                        Text("SSTP VPN client for macOS").foregroundStyle(.secondary)
                        Link("hiiruki.moe", destination: URL(string: "https://hiiruki.moe")!)
                    }
                }
                LabeledContent {
                    Button("Check for Updates…", action: checkForUpdates)
                } label: {
                    Text("Version \(appVersion)").textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }
}
