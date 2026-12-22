import SSTPKit
import SwiftUI

/// Liquid Glass (macOS 26 and later) unless the classic look is chosen in Settings; older systems only have the classic one.
struct MainView: View {
    @AppStorage("classicLook") private var classic = false

    var body: some View {
        if #available(macOS 26, *), !classic { GlassView() } else { ContentView() }
    }
}

/// Profiles in the sidebar, the selected one (or the log) next to it, and the connection in a glass bar floating below.
@available(macOS 26, *)
struct GlassView: View {
    @EnvironmentObject var vpn: VPNModel
    @Environment(\.openWindow) private var openWindow
    @SceneStorage("showLog") private var showLog = false

    var body: some View {
        NavigationSplitView {
            List(selection: $vpn.selectedID) {
                Section("Profiles") {
                    ForEach(vpn.profiles) { p in row(p) }
                }
            }
            // while connected another profile can be looked at, but not while connecting: a certificate prompt that
            // follows is about the selected profile
            .disabled(vpn.busy && vpn.status.state != .connected)
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 280)
            .toolbar {
                Button { vpn.addProfile() } label: { Label("Add profile", systemImage: "plus") }
                    .help("Add profile").disabled(vpn.busy)
            }
        } detail: {
            Group {
                if showLog { LogText().contentMargins(12, for: .scrollContent) } else { form }
            }
            .safeAreaBar(edge: .bottom) { ConnectionBar().padding([.horizontal, .bottom], 12) }
            .scrollEdgeEffectStyle(.hard, for: .bottom) // fields scrolling under the glass must not blur into its text
            .navigationTitle(vpn.current.name.isEmpty ? vpn.current.server : vpn.current.name)
            .toolbar { toolbar }
        }
        .frame(minWidth: 780, idealWidth: 820, minHeight: 520, idealHeight: 700)
    }

    private func row(_ p: Profile) -> some View {
        let active = vpn.status.state == .connected && vpn.sessionProfile?.id == p.id
        return Label {
            VStack(alignment: .leading) {
                Text(p.name.isEmpty ? p.server : p.name)
                if !p.name.isEmpty, !p.server.isEmpty { Text(p.server).font(.caption).foregroundStyle(.secondary) }
            }
            .lineLimit(1)
        } icon: {
            Image(systemName: active ? "lock.shield.fill" : "lock.shield")
                .foregroundStyle(active && p.id != vpn.selectedID ? Color.green : Color.primary) // green is unreadable on the selection
                .accessibilityLabel(active ? Text("Connected") : Text("Disconnected"))
        }
    }

    private var form: some View {
        let fields = ProfileForm(p: vpn.currentBinding, passwordSaved: vpn.savedPasswords.contains(vpn.selectedID))
        return Form {
            if vpn.status.state == .connected { Section { TrafficView() } }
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
        ToolbarItem(placement: .principal) {
            Picker("View", selection: $showLog) {
                Text("Profile").tag(false)
                Text("Log").tag(true)
            }
            .pickerStyle(.segmented)
        }
        ToolbarItemGroup {
            if showLog {
                LogButtons()
            } else {
                Menu {
                    Button("Import Profile…") { vpn.importProfile() }
                    Button("Export Profile…") { vpn.exportProfile() }
                    Divider()
                    Button("Remove this profile", role: .destructive) { vpn.removeCurrentProfile() }.disabled(vpn.profiles.count < 2)
                } label: {
                    Label("Profile actions", systemImage: "ellipsis")
                }
                .help("Import, export or remove a profile").disabled(vpn.busy)
            }
        }
        ToolbarSpacer(.fixed)
        ToolbarItemGroup {
            Button { openWindow(id: "history") } label: { Label("Session History", systemImage: "clock.arrow.circlepath") }
                .help("Session History")
            SettingsLink { Label("Settings", systemImage: "gearshape") }.help("Settings")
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
            if let cert = vpn.status.untrustedCert, vpn.status.state == .disconnected { CertificatePrompt(sha256: cert) }

            HStack(spacing: 12) {
                if vpn.busy, !connected {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: connected ? "lock.shield.fill" : "lock.shield")
                        .font(.title2).foregroundStyle(connected ? Color.green : Color.secondary)
                        .accessibilityHidden(true) // the status line next to it says the same
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(vpn.status.profileName ?? vpn.current.name).font(.headline)
                    Text(vpn.statusLine).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                }
                if let ok = vpn.status.reachable, let host = vpn.sessionProfile?.healthCheck { HealthBadge(host: host, ok: ok) }
                Spacer()
                if vpn.busy {
                    Button("Disconnect") { vpn.disconnect() }.disabled(vpn.status.state == .disconnecting)
                } else {
                    Button("Connect") { vpn.connect() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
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
