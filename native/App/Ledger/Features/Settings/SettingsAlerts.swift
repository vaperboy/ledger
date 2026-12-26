import SwiftUI
import GameCore
import Simulation

struct SettingsAlerts: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var reminderHour: Int = PushAlerts.reminderHour
    @State private var pushOn: Set<PushCategory> = Set(PushAlerts.enabledCategories)

    var body: some View {
        VStack(spacing: MB.Space.xl) {
            SettingsGroup(inset: 0) {
                fact("Quiet hours", SettingsAlertSection.quietHours)
                fact("Most alerts a day", "\(PushPlanner.dailyCap)")
            }
            Text("Alerts need notifications allowed for Magnate in iOS Settings.")
                .mbText(.caption)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, MB.Space.l)
            ForEach(SettingsAlertSection.allCases) { (section: SettingsAlertSection) in
                SettingsGroup(title: section.rawValue, inset: 0) {
                    ForEach(shown(section)) { (c: PushCategory) in row(c) }
                }
            }
        }
    }

    private func shown(_ section: SettingsAlertSection) -> [PushCategory] {
        let franchise: Bool = store.engine?.showsFranchiseAlerts ?? LaterFeatures.offers(.franchise)
        return section.categories.filter { (c: PushCategory) -> Bool in c != .franchise || franchise }
    }

    private func fact(_ title: String, _ value: String) -> some View {
        SettingsRow(title: title) { Text(value).mbText(.body, color: MB.inkSoft) }
            .accessibilityElement(children: .combine)
    }

    private func row(_ c: PushCategory) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            SettingsRow(title: c.title, detail: c.detail) { SettingsSwitch(isOn: binding(c), label: c.title) }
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
