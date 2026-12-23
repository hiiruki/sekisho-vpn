import SSTPKit
import SwiftUI

/// The classic look's separate window; the glass one shows the same parts in the main window.
struct HistoryView: View {
    @EnvironmentObject var vpn: VPNModel

    var body: some View {
        VStack(alignment: .leading) {
            HistoryTable()
            HStack {
                vpn.historySummary.foregroundStyle(.secondary)
                Spacer()
                HistoryButtons()
            }
        }
        .padding()
        .frame(minWidth: 640, minHeight: 300)
    }
}

struct HistoryTable: View {
    @EnvironmentObject var vpn: VPNModel

    var body: some View {
        Table(vpn.sessions) {
            TableColumn("Started") { s in Text(Date(timeIntervalSince1970: s.start).formatted(date: .abbreviated, time: .shortened)) }
                .width(min: 100, ideal: 165)
            TableColumn("Profile", value: \.profile)
            TableColumn("Duration") { s in Text(duration(s.end - s.start)).monospacedDigit() }.width(min: 60, ideal: 70)
            TableColumn("Down") { s in Text(bytes(Double(s.rx))).monospacedDigit() }.width(min: 60, ideal: 75)
            TableColumn("Up") { s in Text(bytes(Double(s.tx))).monospacedDigit() }.width(min: 60, ideal: 75)
            TableColumn("Ended") { s in ending(s).help(s.reason) }
        }
    }

    private func ending(_ s: Session) -> Text {
        if s.dropped { return Text("Dropped: \(s.reason)") }
        return s.reason.isEmpty ? Text("Disconnected") : Text(s.reason)
    }
}

struct HistoryButtons: View {
    @EnvironmentObject var vpn: VPNModel

    var body: some View {
        Button("Export CSV…") { vpn.exportHistory() }.disabled(vpn.sessions.isEmpty)
        Button("Clear History") { vpn.clearHistory() }.disabled(vpn.sessions.isEmpty)
    }
}

extension VPNModel {
    var historySummary: Text {
        let drops = sessions.filter(\.dropped).count
        return Text("\(sessions.count) sessions, \(drops) dropped, ↓ \(bytes(Double(sessions.map(\.rx).reduce(0, +)))) ↑ \(bytes(Double(sessions.map(\.tx).reduce(0, +))))")
    }
}
