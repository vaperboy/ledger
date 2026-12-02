import SwiftUI

struct MBStaleStamp: View {
    let updated: Date?

    private static let formatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()

    private func ago(_ date: Date, now: Date) -> String {
        if now.timeIntervalSince(date) < 45 { return "just now" }
        return Self.formatter.localizedString(for: date, relativeTo: now)
    }

    private func line(now: Date) -> String {
        guard let updated else { return "Not updated yet" }
        if OnlineLink.shared.quality == .offline { return "Showing what you saw \(ago(updated, now: now))." }
        return "Updated \(ago(updated, now: now))"
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            Text(line(now: context.date))
                .font(.caption)
                .foregroundStyle(MB.inkFaint)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("stale-stamp")
        }
    }
}
