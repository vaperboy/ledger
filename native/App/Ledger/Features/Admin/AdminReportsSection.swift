import SwiftUI

struct AdminReportsSection: View {
    let model: AdminCityModel
    @Binding var pending: PendingAction?
    @State private var open: String?

    var body: some View {
        AdminCityNotices(model: model)
        if model.reports.isEmpty {
            AdminCard { Text("Nothing is waiting.").mbText(.body, color: MB.inkSoft) }
        } else {
            ForEach(model.reports) { (r: AdminPlayerReport) in card(r, shown: r.id == (open ?? model.reports.first?.id)) }
        }
    }

    private func card(_ r: AdminPlayerReport, shown: Bool) -> some View {
        AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Button { open = r.id } label: {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        HStack {
                            Text(reasonTitle(r.reason)).mbText(.caption, color: MB.inkSoft)
                            Spacer(minLength: MB.Space.s)
                            Text(Date(timeIntervalSince1970: r.at).formatted(.relative(presentation: .named))).mbText(.caption, color: MB.inkSoft)
                        }
                        if !r.note.isEmpty { Text("\u{201C}" + r.note + "\u{201D}").mbText(.body, color: MB.ink) }
                        Text((r.name.map { "by \($0), " } ?? "") + "reported by \(r.players) \(r.players == 1 ? "player" : "players")")
                            .mbText(.caption, color: MB.inkSoft)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("admin-report-" + r.id)
                if shown { actions(r) }
            }
        }
        .overlay {
            if shown { RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).strokeBorder(MB.brass, lineWidth: MB.Stroke.hair) }
        }
    }

    private func actions(_ r: AdminPlayerReport) -> some View {
        VStack(spacing: MB.Space.s) {
            AdminSplit {
                Button("Dismiss") { model.act(r, "dismiss") }
                    .buttonStyle(MBSecondaryButtonStyle())
                    .accessibilityIdentifier("admin-report-dismiss")
                Button("Hide text") {
                    pending = PendingAction.online(title: "Hide the text?", effect: "the text is removed for every player.", button: "Hide") { model.act(r, "hide") }
                }
                .buttonStyle(MBSecondaryButtonStyle())
                .disabled(!r.hideable)
                .accessibilityIdentifier("admin-report-hide")
            }
            AdminSplit {
                Button("Warn player") {
                    pending = PendingAction.online(title: "Warn the player?", effect: "they get a warning message.", button: "Warn") { model.act(r, "warn") }
                }
                .buttonStyle(MBSecondaryButtonStyle())
                .accessibilityIdentifier("admin-report-warn")
                Button("Suspend") {
                    pending = PendingAction.online(title: "Suspend for 7 days?", effect: "they cannot trade, stand, vote or buy gold for 7 days.",
                                                   button: "Suspend", destructive: true) { model.act(r, "suspend") }
                }
                .buttonStyle(MBNegativeButtonStyle())
                .accessibilityIdentifier("admin-report-suspend")
            }
        }
        .disabled(model.busy)
    }

    private func reasonTitle(_ raw: String) -> String {
        switch raw {
        case "offensiveName": return "Offensive name"
        default: return raw.capitalized
        }
    }
}
