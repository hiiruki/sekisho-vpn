import Charts
import SwiftUI
import SSTPKit

// MARK: views

/// The classic look, on every macOS: everything in one window. GlassView (Glass.swift) is the macOS 26+ one.
struct ContentView: View {
    @EnvironmentObject var vpn: VPNModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        // taller than a small screen (861 pt on a 13" MacBook Air), so it scrolls there, all but the connection
        ScrollView { content }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()
                    connection.padding()
                }
                .background(.bar)
            }
            .frame(width: 540)
            .frame(minHeight: 400)
    }

    private var connection: some View {
        VStack(alignment: .leading, spacing: 12) {
            KillSwitchPauseBanner()
            CertExpiryWarning()

            if let cert = vpn.shownStatus.untrustedCert, !vpn.busy {
                CertificatePrompt(sha256: cert)
            }

            HStack {
                if vpn.status.state == .connecting || vpn.status.state == .disconnecting { ProgressView().controlSize(.small) }
                Text(vpn.statusLine).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).help(vpn.shownStatus.message)
                if let ok = vpn.status.reachable, let host = vpn.sessionProfile?.healthCheck { HealthBadge(host: host, ok: ok) }
                Spacer()
                if vpn.busy {
                    Button("Disconnect") { vpn.disconnect() }.disabled(vpn.status.state == .disconnecting)
                } else {
                    // no .defaultAction: Return while typing in a field above would connect
                    Button("Connect") { vpn.connect() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!vpn.canConnect)
                }
            }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            HelperNotice()

            HStack {
                Picker("Profile", selection: $vpn.selectedID) {
                    ForEach(vpn.profiles) { p in Text(p.name.isEmpty ? p.server : p.name).tag(p.id) }
                }
                .fullWidthMenu()
                Button { vpn.addProfile() } label: { Label("Add profile", systemImage: "plus").labelStyle(.iconOnly) }
                    .help("Add profile")
                Button { vpn.removeProfile(vpn.selectedID) } label: { Label("Remove this profile", systemImage: "minus").labelStyle(.iconOnly) }
                    .help("Remove this profile").disabled(vpn.profiles.count < 2)
                Menu {
                    Button("Import Profile…") { vpn.importProfile() }
                    Button("Export Profile…") { vpn.exportProfile() }
                } label: {
                    Label("Share profiles", systemImage: "square.and.arrow.up.on.square").labelStyle(.iconOnly)
                }
                .menuStyle(.borderlessButton).fixedSize()
                .help("Share profiles as .sekisho files (without passwords)")
            }
            .disabled(vpn.busy)

            ProfileForm(p: vpn.currentBinding, passwordSaved: vpn.savedPasswords.contains(vpn.selectedID)).disabled(vpn.busy)

            if vpn.status.state == .connected { TrafficView() }

            LogView()

            HStack(spacing: 20) {
                StartupToggles()
                Spacer()
                Button("Session History") { openWindow(id: "history") }
            }
            .font(.callout)

            HStack {
                Text("Shortcut to connect or disconnect from any app")
                Spacer()
                ShortcutRecorder()
            }
            .font(.callout)

            VStack(alignment: .leading, spacing: 6) {
                AutoConnectOptions()
            }
            .font(.callout)
        }
        .padding()
    }
}

/// Text in the normal colour next to a coloured symbol: green, orange or blue text is hard to read on white.
struct Note: View {
    let text: Text
    let symbol: String
    let color: Color

    init(_ text: Text, _ symbol: String, _ color: Color) { (self.text, self.symbol, self.color) = (text, symbol, color) }

    var body: some View {
        Label { text } icon: { Image(systemName: symbol).foregroundStyle(color) }
    }
}

/// Installing or updating the root helper, and what went wrong with it.
struct HelperNotice: View {
    @EnvironmentObject var vpn: VPNModel

    var body: some View {
        if !vpn.helperReachable || vpn.helperOutdated {
            VStack(alignment: .leading, spacing: 6) {
                Text(vpn.helperOutdated
                     ? "The installed root helper (sstpd) is older than this app. Update it to connect (this drops an active VPN)."
                     : "The root helper (sstpd) is not running. It creates the VPN interface and needs an admin password to install once.")
                    .font(.callout)
                Button(vpn.helperOutdated ? "Update Helper…" : "Install Helper…") { vpn.installHelper() }
            }
        }
        if let e = vpn.installError {
            Note(Text(e), "exclamationmark.triangle.fill", .red).font(.caption).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct StartupToggles: View {
    @EnvironmentObject var vpn: VPNModel

    var body: some View {
        Toggle("Launch at login", isOn: Binding(get: { vpn.launchAtLogin }, set: { vpn.setLaunchAtLogin($0) }))
        Toggle("Connect when the app starts", isOn: $vpn.connectOnLaunch)
    }
}

struct AutoConnectOptions: View {
    @EnvironmentObject var vpn: VPNModel

    var body: some View {
        Toggle("Connect automatically when not on a trusted network", isOn: $vpn.autoConnectUntrusted)
        if vpn.autoConnectUntrusted {
            HStack {
                TextField("Trusted Wi-Fi", text: $vpn.trustedNetworks, prompt: Text("Trusted Wi-Fi names, e.g. Office, Office-5G"))
                if let ssid = vpn.currentSSID, !vpn.trustedList.contains(ssid) {
                    Button("Trust “\(ssid)”") { vpn.trustCurrentNetwork() }
                }
            }
            TextField("Trusted host", text: $vpn.trustedHost, prompt: Text("or an internal host, e.g. intranet.hiiruki.moe"))
                .help("A host that answers only on the company's own network. When it is reachable without the VPN, you are there and Sekisho does not connect. Works on cable and without Location permission.")
            if let reachable = vpn.trustedHostReachable, let host = parseHostPort(vpn.trustedHost)?.host {
                Note(reachable ? Text("\(host) answers without the VPN: on the trusted network")
                               : Text("\(host) does not answer without the VPN: not on the trusted network"),
                     reachable ? "checkmark.circle" : "network", reachable ? .green : .secondary)
                    .font(.caption)
            }
            if vpn.wifiNameHidden, parseHostPort(vpn.trustedHost) == nil {
                Note(Text("macOS hides the Wi-Fi name, so this network is skipped. Allow Sekisho in System Settings → Privacy & Security → Location Services."),
                     "exclamationmark.triangle.fill", .orange)
                    .font(.caption).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct ProfileForm: View {
    @Binding var p: Profile
    let passwordSaved: Bool

    var body: some View {
        Form {
            account
            routing
            connection
            certificate
            ProfileProblem(p: p)
        }
    }

    // the glass look shows these as sections
    @ViewBuilder var account: some View {
        TextField("Name", text: $p.name)
        TextField("Server", text: $p.server, prompt: Text("vpn.hiiruki.moe"))
        TextField("Port", value: $p.port, format: .number.grouping(.never))
        TextField("Backup servers", text: $p.backupServers, prompt: Text("optional: vpn2.hiiruki.moe, vpn3.hiiruki.moe:8443"))
            .help("Tried in this order when the server cannot be reached, or when the health check keeps failing. Every connect starts with the main server again.")
        TextField("Username", text: $p.username)
        if p.savePassword {
            SecureField("Password", text: $p.password, prompt: passwordSaved ? Text("saved in the Keychain") : nil)
                .help("Type a new password to replace the saved one.")
        }
        Toggle("Remember password", isOn: Binding(get: { p.savePassword }, set: {
            p.savePassword = $0
            if !$0 { p.password = "" } // and the Keychain item goes too (VPNModel.saveProfiles)
        }))
        .help("Off: the password is asked for on every connect and never stored.")
        Toggle("Ask for a one-time code", isOn: $p.askCode)
            .help("For servers that expect a code from an authenticator app right after the password. Automatic reconnects cannot reuse the code.")
    }

    @ViewBuilder var routing: some View {
        TextField("Split tunnel", text: $p.routes, prompt: Text("empty = all traffic; or 10.10.0.0/16, intranet.hiiruki.moe"))
            .help("Subnets or hostnames to send through the VPN. Hostnames are resolved by the VPN's DNS and refreshed every 5 minutes.")
        Toggle("Routes from the server", isOn: $p.serverRoutes)
            .help("Split tunnel with the subnets and DNS suffix the server hands out, as Windows clients get them (Windows RRAS, SoftEther), plus any listed above. If the server sends none, only the listed ones go through the VPN.")
        TextField("DNS domains", text: $p.dnsDomains, prompt: Text(p.isFullTunnel ? "all DNS uses the VPN" : "e.g. hiiruki.moe"))
            .disabled(p.isFullTunnel)
        TextField("Bypass the VPN", text: $p.bypass, prompt: Text(p.isFullTunnel ? "optional: 162.159.128.0/19, zoom.us" : "full tunnel only"))
            .disabled(!p.isFullTunnel)
            .help("Full tunnel only: subnets or hostnames that keep using your normal network, e.g. for voice and video calls, which stutter over SSTP. Services whose addresses change often need their subnets. Not together with the kill switch.")
        Toggle("Kill switch: block internet while the VPN is down", isOn: $p.killSwitch)
            .disabled(!p.isFullTunnel)
            .help("Full tunnel only. Stays on through reconnects until you disconnect.")
    }

    @ViewBuilder var connection: some View {
        Toggle("Reconnect automatically", isOn: $p.autoReconnect)
        TextField("Auto-connect on Wi-Fi", text: $p.wifiNetworks, prompt: Text("optional: Home, iPhone"))
            .help("With Connect automatically on, joining one of these Wi-Fi networks (comma-separated) uses this profile; elsewhere the selected profile is used.")
        TextField("Health check", text: $p.healthCheck, prompt: Text("optional: intranet.hiiruki.moe or host:8080"))
            .help("An internal host that must accept connections through the VPN. Checked every 30 s; after 90 s unreachable the VPN reconnects (with Reconnect automatically).")
    }

    @ViewBuilder var certificate: some View {
        Toggle("Always pin the server certificate", isOn: $p.alwaysPin)
            .help("Accept only the pinned certificate, even when macOS trusts another one: a misused certificate authority or a TLS-inspecting proxy cannot pose as the server. With nothing pinned yet, the certificate of the next connection is pinned. When the server renews its certificate, Sekisho asks before trusting the new one.")
        if let pin = p.pinnedCert { LabeledContent("Pinned certificate") { pinned(pin, server: nil) } }
        ForEach(p.backupPins.sorted { $0.key < $1.key }, id: \.key) { server, pin in
            LabeledContent(server) { pinned(pin, server: server) }
        }
    }

    private func pinned(_ pin: String, server: String?) -> some View {
        HStack {
            Text(fingerprint(pin).prefix(23) + "…").font(.caption.monospaced()).help(fingerprint(pin))
            Button("Forget") { p.setPin(nil, for: server) }
        }
    }
}

/// Why the profile cannot connect yet.
struct ProfileProblem: View {
    let p: Profile

    var body: some View {
        if !p.server.isEmpty, let problem = p.problem {
            Note(Text(problem.text), "exclamationmark.triangle.fill", .red).font(.caption).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct CertificatePrompt: View {
    @EnvironmentObject var vpn: VPNModel
    let sha256: String

    var body: some View {
        let pinned = vpn.current.pin(for: vpn.status.server) != nil
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                Label(pinned ? "The server's certificate is not the pinned one" : "macOS does not trust this server's certificate",
                      systemImage: "exclamationmark.shield").bold()
                if let server = vpn.status.server, !vpn.current.backupServers.isEmpty { Text(server) } // which of them
                Text("SHA-256  " + fingerprint(sha256))
                    .font(.caption.monospaced()).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true) // the whole fingerprint must be comparable
                Text(pinned
                     ? "The server may have renewed its certificate, or someone may be posing as it. Trust the new one only if your VPN administrator confirms this fingerprint; it then replaces the pinned one."
                     : "Trust it only if this fingerprint matches the one from your VPN administrator. It will be pinned: if the server later presents a different certificate, the connection is refused.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Trust This Certificate and Connect") { vpn.trustAndConnect(sha256) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Ticks with the speeds, so it never differs from the duration next to them.
struct ConnectedTime: View {
    @EnvironmentObject var traffic: Traffic
    let since: Double

    var body: some View { Text("Connected — \(duration(since: since))").monospacedDigit() }
}

struct TrafficView: View {
    @EnvironmentObject var vpn: VPNModel
    @EnvironmentObject var traffic: Traffic

    private var timeRange: ClosedRange<Int> {
        let last = traffic.now.history.last?.id ?? 1
        return last - max(traffic.now.history.count - 1, 1)...last
    }

    var body: some View {
        let now = traffic.now
        let down = speed(now.rxRate), downTotal = bytes(Double(now.rxBytes)), up = speed(now.txRate), upTotal = bytes(Double(now.txBytes))
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 18) {
                Note(Text(verbatim: "\(down)  (\(downTotal))"), "arrow.down.circle", .blue)
                    .help("Current speed (total this session)")
                    .accessibilityLabel(Text("Download \(down), \(downTotal) this session"))
                Note(Text(verbatim: "\(up)  (\(upTotal))"), "arrow.up.circle", .green)
                    .help("Current speed (total this session)")
                    .accessibilityLabel(Text("Upload \(up), \(upTotal) this session"))
                Spacer()
                if let ms = now.latency {
                    Label(latency(ms), systemImage: "stopwatch").help("Round trip to the VPN server")
                        .accessibilityLabel(Text("Latency \(latency(ms))"))
                }
                if let since = vpn.status.since {
                    Label(duration(since: since), systemImage: "clock").accessibilityLabel(Text("Connected — \(duration(since: since))"))
                }
            }
            .monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.8)

            Chart(now.history) { s in
                LineMark(x: .value("Time", s.id), y: .value("Speed", s.rx), series: .value("Direction", "Download"))
                    .foregroundStyle(.blue)
                LineMark(x: .value("Time", s.id), y: .value("Speed", s.tx), series: .value("Direction", "Upload"))
                    .foregroundStyle(.green)
            }
            .chartXScale(domain: timeRange) // the automatic one starts at 0, squeezing the line to the right as ids grow
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                    AxisGridLine()
                    AxisValueLabel { if let d = v.as(Double.self) { Text(compactRate(d)) } }
                }
            }
            .frame(height: 70)
        }
    }
}

struct LogView: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 6) {
            HStack { // not the box's label: VoiceOver cannot reach buttons in there
                Text("Log")
                Spacer()
                LogButtons().labelStyle(.titleOnly).controlSize(.small)
                Button("Diagnostics") { openWindow(id: "diagnostics") }.controlSize(.small)
            }
            GroupBox { LogText().frame(height: 150) }
        }
    }
}

/// The log, scrolled to its newest line.
struct LogText: View {
    @EnvironmentObject var vpn: VPNModel

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                // one Text, so a selection can span lines (separate Texts select one line at a time)
                Text(vpn.logs.joined(separator: "\n"))
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
                Color.clear.frame(height: 1).id("end")
            }
            .onAppear { proxy.scrollTo("end", anchor: .bottom) }
            .onChange(of: vpn.logs.count) { _ in proxy.scrollTo("end", anchor: .bottom) } // follow new lines
        }
    }
}

struct LogButtons: View {
    @EnvironmentObject var vpn: VPNModel

    var body: some View {
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(vpn.logs.joined(separator: "\n") + "\n", forType: .string)
        } label: { Label("Copy All", systemImage: "doc.on.doc") }
        .help("Copy All").disabled(vpn.logs.isEmpty)
        Button { vpn.exportLogs() } label: { Label("Export…", systemImage: "square.and.arrow.up") }
            .help("Export…").disabled(vpn.logs.isEmpty)
    }
}

/// Click, then press the new shortcut (with ⌘, ⌥ or ⌃); Esc cancels.
struct ShortcutRecorder: View {
    @EnvironmentObject var vpn: VPNModel
    @StateObject private var recording = Recording() // @State is a macro whose plugin Command Line Tools lack

    final class Recording: ObservableObject {
        @Published var monitor: Any?
    }

    var body: some View {
        HStack(spacing: 6) {
            Button(recording.monitor != nil ? String(localized: "Type a shortcut…") : (vpn.shortcut?.label ?? String(localized: "Off"))) {
                recording.monitor == nil ? record() : stop()
            }
            .monospacedDigit()
            if vpn.shortcut != nil, recording.monitor == nil {
                Button("Turn Off") { vpn.setShortcut(nil) }
            }
        }
    }

    private func record() {
        vpn.setShortcutActive(false)
        recording.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == 53 { // Esc
                stop()
            } else if let s = Shortcut(e) {
                vpn.setShortcut(s)
                stop()
            } else {
                NSSound.beep() // needs ⌘, ⌥ or ⌃
            }
            return nil
        }
    }

    private func stop() {
        if let m = recording.monitor { NSEvent.removeMonitor(m) }
        recording.monitor = nil
        vpn.setShortcutActive(true)
    }
}

extension View {
    /// Apps built with the macOS 26 SDK or later get menus as wide as their selection; the classic layout fills the row.
    @ViewBuilder func fullWidthMenu() -> some View {
        if #available(macOS 26, *) { buttonSizing(.flexible) } else { self }
    }
}

/// ✓/✗ for the health check host of the running session.
struct HealthBadge: View {
    let host: String
    let ok: Bool

    var body: some View {
        Note(Text(host), ok ? "checkmark.circle.fill" : "xmark.octagon.fill", ok ? .green : .red)
            .lineLimit(1)
            .help(ok ? "Reachable through the VPN" : "Not reachable through the VPN")
            .accessibilityValue(ok ? Text("Reachable through the VPN") : Text("Not reachable through the VPN"))
    }
}

/// While reconnecting behind the kill switch: offers a 2-minute pause so a Wi-Fi login page can load.
struct KillSwitchPauseBanner: View {
    @EnvironmentObject var vpn: VPNModel

    var body: some View {
        if let until = vpn.status.killSwitchPausedUntil {
            Note(Text("Kill switch paused until \(Date(timeIntervalSince1970: until).formatted(date: .omitted, time: .shortened)) for the network login page"),
                 "pause.circle.fill", .orange)
                .font(.caption)
        } else if vpn.killSwitchHolding {
            VStack(alignment: .leading, spacing: 4) {
                Text("Can't reach the VPN server. If this Wi-Fi needs a login page (hotel, café), the kill switch is blocking it.")
                    .font(.caption).fixedSize(horizontal: false, vertical: true)
                Button("Open Login Page (pause kill switch for 2 min)") { vpn.pauseKillSwitch() }.controlSize(.small)
            }
        }
    }
}

struct CertExpiryWarning: View {
    @EnvironmentObject var vpn: VPNModel

    var body: some View {
        if let warning = vpn.certWarning {
            VStack(alignment: .leading, spacing: 2) {
                Note(Text(warning), "exclamationmark.triangle.fill", .orange)
                Text(vpn.certAdvice).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .font(.caption)
        }
    }
}

