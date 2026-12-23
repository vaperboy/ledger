import SwiftUI

struct SettingsAlerts: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var reminderHour: Int = PushAlerts.reminderHour
    @State private var pushOn: Set<PushCategory> = Set(PushAlerts.enabledCategories)

    var body: some View {
        VStack(spacing: MB.Space.gutter) {
            MBCardSection("Notifications") {
                MBRowStack(inset: 0) {
                    fact("Quiet hours", SettingsAlertSection.quietHours)
                    fact("Most alerts a day", "\(PushPlanner.dailyCap)")
                }
                Text("Alerts need notifications allowed for Ledger in iOS Settings.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(SettingsAlertSection.allCases) { (section: SettingsAlertSection) in
                MBCardSection(section.rawValue) {
                    MBRowStack(inset: 0) {
                        ForEach(section.categories) { (c: PushCategory) in row(c) }
                    }
                }
            }
        }
    }

    private func fact(_ title: String, _ value: String) -> some View {
        MBRow(title: title, trailing: { Text(value).mbText(.rowFigure, color: MB.ink) })
    }

    private func row(_ c: PushCategory) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBRow(title: c.title, subtitle: c.detail) { MBSwitch(isOn: binding(c), label: c.title) }
            if c == .daily && pushOn.contains(c) { reminderHours }
        }
    }

    private var reminderHours: some View {
        WrapRow(spacing: MB.Space.s) {
            ForEach(PushPlanner.reminderHours, id: \.self) { (hour: Int) in
                MBChip(title: SettingsAlertSection.clock(hour), isSelected: reminderHour == hour) {
                    reminderHour = hour
                    PushAlerts.reminderHour = hour
                    store.saved("daily reminder at \(hour):00")
                }
                .accessibilityIdentifier("reminder-hour-\(hour)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, MB.Space.s)
    }

    private func binding(_ c: PushCategory) -> Binding<Bool> {
        Binding<Bool>(get: { pushOn.contains(c) }, set: { (v: Bool) in
            if v { pushOn.insert(c) } else { pushOn.remove(c) }
            PushAlerts.setEnabled(c, v)
            if v && Reminders.promptsAllowed { Reminders.requestPermission() }
            store.saved(c.title.lowercased() + " alerts " + (v ? "on" : "off"))
            Task { await PushAlerts.sync(service: online.service, signedIn: online.isSignedIn) }
        })
    }
}
