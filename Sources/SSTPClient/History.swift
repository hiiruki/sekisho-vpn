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
    var historySummary: Text { summary(sessions) }

    /// This calendar month's finished sessions of the selected profile; nil without any.
    var monthSummary: Text? {
        guard let month = Calendar.current.dateInterval(of: .month, for: Date())?.start.timeIntervalSince1970 else { return nil }
        let mine = sessions.filter { $0.profile == current.name && $0.start >= month }
        return mine.isEmpty ? nil : summary(mine)
    }

    /// The helper keeps the last 200 sessions; more than that in one month, and its first ones are missing.
    var monthIncomplete: Bool {
        guard sessions.count >= 200, let oldest = sessions.last?.start else { return false }
        return Calendar.current.isDate(Date(timeIntervalSince1970: oldest), equalTo: Date(), toGranularity: .month)
    }

    private func summary(_ s: [Session]) -> Text {
        Text("\(s.count) sessions, \(s.filter(\.dropped).count) dropped, ↓ \(bytes(Double(s.map(\.rx).reduce(0, +)))) ↑ \(bytes(Double(s.map(\.tx).reduce(0, +))))")
    }
}
