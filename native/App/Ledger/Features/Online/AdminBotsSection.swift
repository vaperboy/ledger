import SwiftUI
import Countries

struct AdminBotsSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?

    @Environment(\.mbAccent) private var accent
    @State private var count: Double = 0

    var body: some View {
        if let bots = model.bots {
            VStack(alignment: .leading, spacing: MB.Space.xl) {
                controls(bots)
                companies(bots)
            }
            .onAppear { count = Double(bots.target) }
            .onChange(of: bots.target) { _, new in count = Double(new) }
        }
    }

    private func controls(_ bots: AdminBots) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            AdminHeading(title: "Bots", note: "Bot players and their companies keep markets and boards busy. Changes apply to every player.")
            AdminCard {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    HStack(spacing: MB.Space.s) {
                        AdminRow(title: bots.paused ? "Paused" : "Running", detail: "\(bots.active) active, \(bots.companies.count) companies")
                        Button(bots.paused ? "Resume" : "Pause") {
                            MBHaptics.play(.tick)
                            let pause: Bool = !bots.paused
                            pending = PendingAction.online(
                                title: pause ? "Pause the bots?" : "Resume the bots?",
                                effect: pause ? "bot companies stop trading, ordering and posting until you resume. Their cash stays as it is. It is logged."
                                    : "bot companies start trading, ordering and posting again. It is logged.",
                                button: pause ? "Pause" : "Resume", tone: pause ? .warning : .success, icon: pause ? "pause.circle" : "play.circle") {
                                Task { await model.setBotsPaused(pause) }
                            }
                        }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .disabled(model.busy)
                        .accessibilityIdentifier("admin-bots-pause")
                    }
                    Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
                    HStack(spacing: MB.Space.s) {
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text("Bot count").mbText(.body, color: MB.ink)
                            Text(bots.count == nil ? "Automatic, now \(bots.automatic)" : "Set by you, automatic would be \(bots.automatic)")
                                .mbText(.caption, color: MB.inkSoft)
                        }
                        Spacer(minLength: MB.Space.s)
                        MBStepper(value: $count, range: 0...40, label: "Bot count")
                            .accessibilityIdentifier("admin-bots-count")
                    }
                    HStack(spacing: MB.Space.s) {
                        Button("Automatic") {
                            MBHaptics.play(.tick)
                            Task { await model.setBotCount(nil) }
                        }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                        .disabled(model.busy || bots.count == nil)
                        .accessibilityIdentifier("admin-bots-automatic")
                        Button("Set count") {
                            MBHaptics.play(.tick)
                            let n: Int = Int(count)
                            pending = PendingAction.online(
                                title: "Set \(n) bots?",
                                effect: "the game keeps \(n) bot players instead of the automatic number. Extra bot companies close and missing ones open. It is logged.",
                                button: "Set count", tone: .warning, icon: "person.2") {
                                Task { await model.setBotCount(n) }
                            }
                        }
                        .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                        .disabled(model.busy || Int(count) == bots.count)
                        .accessibilityIdentifier("admin-bots-set")
                    }
                }
            }
        }
    }

    private func companies(_ bots: AdminBots) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            AdminHeading(title: "Bot companies", note: "Richest first. Cash is in each company's own currency.")
            if bots.companies.isEmpty {
                AdminCard { Text("No bot companies are open.").mbText(.body, color: MB.inkSoft) }
            } else {
                AdminCard {
                    VStack(spacing: 0) {
                        ForEach(Array(bots.companies.enumerated()), id: \.element.id) { (i: Int, c: AdminBotCompany) in
                            if i > 0 { Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair) }
                            row(c)
                        }
                    }
                }
            }
        }
    }

    private func row(_ c: AdminBotCompany) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(c.name).mbText(.bodyStrong, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    Text(c.trade + " \u{00B7} " + c.city + ", " + c.country).mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                Text(amount(c.cash, c.currency)).mbText(.rowFigure).foregroundStyle(c.cash < 0 ? MB.loss : MB.ink)
            }
            HStack(spacing: MB.Space.s) {
                MBStatusPill(text: c.healthTitle, state: state(c.health))
                if c.status != "open" { MBStatusPill(text: "Closing", state: .tight) }
                Text("\(c.staff) staff").mbText(.caption, color: MB.inkFaint)
            }
            ForEach(Array(c.actions.prefix(3).enumerated()), id: \.offset) { (_: Int, a: AdminBotAction) in
                HStack(alignment: .firstTextBaseline) {
                    Text(text(a, c.currency)).mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: MB.Space.s)
                    Text(Date(timeIntervalSince1970: a.at).formatted(.relative(presentation: .named))).mbText(.caption, color: MB.inkFaint)
                }
            }
        }
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func amount(_ v: Double, _ currency: String) -> String { NumberStyle.home.number(v) + " " + currency }

    private func text(_ a: AdminBotAction, _ currency: String) -> String {
        let figure: String = a.amount.map { (v: Double) -> String in " " + amount(v, currency) } ?? ""
        switch a.kind {
        case "sales": return "Sales" + figure
        case "costs": return "Costs paid" + figure
        case "contract": return "Signed a supply contract"
        default: return "Capital moved" + figure
        }
    }

    private func state(_ health: String) -> MBStatusPill.State {
        switch OnlineCompanyHealth(rawValue: health) {
        case .thriving, .growing: return .ok
        case .struggling: return .bad
        default: return .closed
        }
    }
}
