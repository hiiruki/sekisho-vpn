import SSTPKit
import SwiftUI

/// One server's run through the steps of a connection, by "Test Connection".
struct ServerTest: Identifiable {
    enum State { case waiting, running, passed, failed }

    let id: Int
    let address: String
    let username: String
    let pinned: Bool
    var state = State.waiting
    var status = Status()
    var ip: String?

    func state(of step: Stage) -> State {
        guard state == .running || state == .failed, let now = status.stage else { return state }
        let order = Stage.allCases
        let (a, b) = (order.firstIndex(of: step)!, order.firstIndex(of: now)!)
        return a < b ? .passed : a == b ? state : .waiting
    }

    /// What a passed step found out.
    func result(of step: Stage) -> String {
        switch step {
        case .name: ip ?? ""
        case .certificate:
            [pinned ? String(localized: "pinned") : nil,
             status.certExpires.map { String(localized: "valid until \(Date(timeIntervalSince1970: $0).formatted(date: .abbreviated, time: .omitted))") }]
                .compactMap { $0 }.joined(separator: ", ")
        case .login: username
        case .address: status.localIP ?? ""
        case .port, .sstp: ""
        }
    }
}

/// Tests the selected profile's servers step by step, and saves a report for the VPN administrator.
struct DiagnosticsView: View {
    @EnvironmentObject var vpn: VPNModel

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    if vpn.testing {
                        Button("Stop") { vpn.stopTest() }
                    } else {
                        Button("Test Connection") { vpn.testConnection() }.disabled(!vpn.canTest)
                    }
                } label: {
                    Text(vpn.current.name.isEmpty ? vpn.current.server : vpn.current.name)
                    Text(vpn.busy ? "Disconnect first: the test logs in to the server itself."
                         : "Goes through every step of a connection, including the login, without changing this Mac's network.")
                }
                ProfileProblem(p: vpn.current)
            }
            ForEach(vpn.tests) { t in
                Section(t.address) {
                    ForEach(Stage.allCases, id: \.self) { StepRow(step: $0, test: t) }
                }
            }
            Section {
                LabeledContent {
                    Button("Save Report…") { vpn.exportDiagnostics() }
                } label: {
                    Text("Report for your VPN administrator")
                    Text("The log, routes, DNS and interface details, and the last test. No passwords.")
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct StepRow: View {
    let step: Stage
    let test: ServerTest

    var body: some View {
        let state = test.state(of: step)
        HStack(alignment: .firstTextBaseline) { // not LabeledContent: a form lays those out anew when the result appears
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text(step.title).foregroundStyle(state == .waiting ? .secondary : .primary)
                    if state == .failed {
                        Text(test.status.explanation)
                        if test.status.failure == .certificate || test.status.failure == .wrongPin {
                            Text("Connect to see its fingerprint and decide.")
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            } icon: {
                switch state {
                case .waiting: Image(systemName: "circle").foregroundStyle(.tertiary)
                case .running: ProgressView().controlSize(.small)
                case .passed: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case .failed: Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
                }
            }
            Spacer()
            if state == .passed, case let found = test.result(of: step), !found.isEmpty {
                Text(found).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(state == .passed ? Text("Passed") : state == .failed ? Text("Failed") : state == .running ? Text("Running") : Text("Not tested"))
    }
}

extension VPNModel {
    var canTest: Bool { !busy && !testing && current.problem == nil }

    /// Runs in the app, with the tunnel code the helper uses, up to the point where that would change the network.
    func testConnection() {
        guard canTest else { return }
        withCredentials(current, button: String(localized: "Test Connection")) { [weak self] p in
            guard let self, canTest else { return }
            // a one-time code works once, so only for the first server
            let servers = p.askCode ? Array(p.perServer.prefix(1)) : p.perServer
            tests = servers.enumerated().map { ServerTest(id: $0, address: $1.address, username: $1.username, pinned: $1.pinnedCert != nil) }
            test(0, of: servers)
        }
    }

    func stopTest() {
        guard let t = tester else { return }
        tester = nil // its end is not a result
        t.stop()
        tests = tests.filter { $0.state == .passed || $0.state == .failed }
    }

    private func test(_ i: Int, of servers: [Profile]) {
        guard i < servers.count else { return tester = nil }
        tests[i].state = .running
        let t = Tunnel(profile: servers[i], queue: .main, connectTimeout: 10, test: true)
        // all three arrive on the main queue, the tunnel's
        t.onAddress = { [weak self, weak t] ip in
            MainActor.assumeIsolated { if let self, self.tester === t { self.tests[i].ip = ip } }
        }
        t.onStatus = { [weak self, weak t] s in
            MainActor.assumeIsolated { if let self, self.tester === t { self.tests[i].status = s } }
        }
        t.onEnded = { [weak self, weak t] message, _ in
            MainActor.assumeIsolated {
                guard let self, let t, self.tester === t else { return }
                self.tests[i].status = t.status
                self.tests[i].status.message = message ?? ""
                self.tests[i].state = message == nil && t.status.localIP != nil ? .passed : .failed
                self.test(i + 1, of: servers)
            }
        }
        tester = t
        t.start()
    }

    /// For the report, in English like the rest of it.
    var testReport: String {
        tests.map { t in
            let steps = Stage.allCases.map { "\($0.rawValue): \(t.state(of: $0))" }.joined(separator: ", ")
            return "\(t.address) (\(t.ip ?? "no address")): \(steps)" + (t.state == .failed ? "\n  \(t.status.message)" : "")
        }.joined(separator: "\n")
    }
}
