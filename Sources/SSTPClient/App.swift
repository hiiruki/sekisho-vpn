import SwiftUI
import Sparkle

@main
struct SSTPClientApp: App {
    @StateObject private var vpn = VPNModel.shared
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var updates = Updates()

    var body: some Scene {
        Window("Sekisho", id: "main") {
            MainView().environmentObject(vpn).environmentObject(vpn.traffic).environmentObject(updates)
        }
        .windowResizability(.contentSize)

        Window("Session History", id: "history") {
            HistoryView().environmentObject(vpn)
        }
        .defaultSize(width: 760, height: 420)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Import Profile…") { vpn.importProfile() }
                Button("Export Profile…") { vpn.exportProfile() }
            }
            CommandGroup(replacing: .appInfo) {
                Button("About Sekisho") { showAbout() }
                Button("Check for Updates…") { updates.check() }
                Divider()
                Button("Uninstall Helper…") { vpn.uninstallHelper() }.disabled(!vpn.helperReachable)
            }
        }

        Window("Diagnostics", id: "diagnostics") {
            DiagnosticsView().environmentObject(vpn).frame(minWidth: 480, minHeight: 360)
        }
        .defaultSize(width: 520, height: 600)

        Settings { SettingsView { updates.check() }.environmentObject(vpn) }

        // a panel, not an NSMenu: the menu would be rebuilt every second (live speeds) and jump while open
        MenuBarExtra {
            MenuPanel().environmentObject(vpn).environmentObject(vpn.traffic)
        } label: {
            if vpn.status.state == .connected {
                MenuBarSpeed(rates: vpn.traffic.menuBar)
            } else if vpn.killSwitchHolding {
                Image(systemName: "exclamationmark.shield.fill") // internet blocked until the VPN is back
                    .accessibilityLabel(Text("VPN reconnecting; the kill switch blocks the internet"))
            } else if vpn.busy {
                Image(systemName: "shield.lefthalf.filled") // connecting, reconnecting or disconnecting
                    .accessibilityLabel(Text("VPN connecting"))
            } else {
                Image(systemName: "lock.shield").accessibilityLabel(Text("VPN disconnected"))
            }
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarSpeed: View {
    @ObservedObject var rates: MenuBarRates

    var body: some View {
        Image(nsImage: menuBarSpeedImage(rx: rates.now.rx, tx: rates.now.tx))
            .accessibilityLabel(Text("VPN connected, down \(speed(rates.now.rx)), up \(speed(rates.now.tx))"))
    }
}

/// Sparkle's updater. Feed and EdDSA key come from Info.plist (SUFeedURL, SUPublicEDKey: scripts/build-app.sh).
@MainActor
final class Updates: NSObject, ObservableObject, SPUUpdaterDelegate {
    /// Found but not installed ("Remind Me Later" keeps it); nil when up to date or skipped.
    @Published private(set) var available: String?
    private var controller: SPUStandardUpdaterController!

    override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
    }

    func check() { controller.checkForUpdates(nil) }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) { available = item.displayVersionString }
    func updaterDidNotFindUpdate(_ updater: SPUUpdater) { available = nil }
    func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice, forUpdate item: SUAppcastItem, state: SPUUserUpdateState) {
        if choice == .skip { available = nil }
    }
}

/// Standard About panel (name, version, copyright come from Info.plist) plus a line and the website.
func showAbout() {
    let center = NSMutableParagraphStyle()
    center.alignment = .center
    let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
    let credits = NSMutableAttributedString(string: String(localized: "SSTP VPN client for macOS") + "\n", attributes: [
        .font: font, .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: center,
    ])
    credits.append(NSAttributedString(string: "hiiruki.moe", attributes: [
        .font: font, .link: URL(string: "https://hiiruki.moe")!, .paragraphStyle: center,
    ]))
    NSApp.activate(ignoringOtherApps: true)
    NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
}

/// Receives sekisho:// links (Launch Services delivers them as "open URLs") and holds quitting until the VPN is down.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { VPNModel.shared.open(url) }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        VPNModel.shared.disconnectForQuit() ? .terminateLater : .terminateNow
    }
}

