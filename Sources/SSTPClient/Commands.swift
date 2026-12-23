import SwiftUI

/// The menu bar: everything the windows can do, also from the keyboard.
struct AppCommands: Commands {
    @ObservedObject var vpn: VPNModel
    let checkForUpdates: () -> Void
    @Environment(\.openWindow) private var openWindow
    @AppStorage("pane") private var pane: Pane?
    @AppStorage("classicLook") private var classic = false

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Sekisho") { showAbout() }
            Button("Check for Updates…", action: checkForUpdates)
            Divider()
            Button("Uninstall Helper…") { vpn.uninstallHelper() }.disabled(!vpn.helperReachable)
        }
        CommandGroup(replacing: .newItem) {
            Button("Add Profile") { show(nil); vpn.addProfile() }.keyboardShortcut("n").disabled(vpn.busy)
            Button("Duplicate Profile") { show(nil); vpn.duplicateProfile(vpn.selectedID) }.keyboardShortcut("d").disabled(vpn.busy)
            Button("Remove Profile…") { vpn.removeProfile(vpn.selectedID) }.disabled(vpn.busy || vpn.profiles.count < 2)
            Divider()
            Button("Import Profile…") { vpn.importProfile() }.keyboardShortcut("o")
            Button("Export Profile…") { vpn.exportProfile() }
        }
        SidebarCommands()
        CommandGroup(before: .sidebar) {
            Button("Profile") { show(nil) }.keyboardShortcut("1")
            Button("Log") { show(.log) }.keyboardShortcut("2")
            Button("Session History") { show(.history) }.keyboardShortcut("3")
            Button("Diagnostics") { show(.diagnostics) }.keyboardShortcut("4")
            Divider()
        }
        CommandMenu("Connection") {
            if vpn.busy {
                Button("Disconnect") { vpn.disconnect() }.keyboardShortcut("k").disabled(vpn.status.state == .disconnecting)
            } else {
                Button("Connect") { vpn.connect() }.keyboardShortcut("k").disabled(!vpn.canConnect)
            }
            Button("Test Connection") { show(.diagnostics); vpn.testConnection() }.keyboardShortcut("t").disabled(!vpn.canTest)
        }
        CommandGroup(replacing: .help) {
            Link("Sekisho Help", destination: URL(string: "https://github.com/hiiruki/sekisho-vpn#using-profiles")!)
            Link("Report a Problem", destination: URL(string: "https://github.com/hiiruki/sekisho-vpn/issues")!)
        }
    }

    private func show(_ p: Pane?) {
        if #available(macOS 26, *), !classic {
            pane = p
            openWindow(id: "main")
        } else {
            openWindow(id: p == .log ? "main" : p?.rawValue ?? "main") // the log is in the main window
        }
    }
}
