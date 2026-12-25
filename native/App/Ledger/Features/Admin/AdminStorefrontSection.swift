import SwiftUI
import Simulation

struct AdminStorefrontSection: View {
    @Binding var pending: PendingAction?
    @Environment(OnlineSession.self) private var online
    @State private var rules: [StorefrontRule] = []
    @State private var code = ""
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            AdminHeading(title: "Countries", note: "Paid random boxes and selling looks from boxes for gold, by App Store country (three letters, like BEL).")
            ForEach(rules) { (r: StorefrontRule) in card(r) }
            MBField(text: $code, placeholder: "Add a country code")
                .accessibilityIdentifier("admin-storefront-code")
            Button("Add country") {
                let added: String = code.uppercased()
                ask(StorefrontRule(storefront: added, paidBoxes: false, lookTrade: false), "Boxes and look trading close in \(added).")
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .disabled(code.count != 3)
            .accessibilityIdentifier("admin-storefront-add")
            if let failure { Text(failure).mbText(.caption, color: MB.loss) }
        }
        .task { await load() }
    }

    private func card(_ r: StorefrontRule) -> some View {
        AdminCard {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(r.storefront).mbText(.cardTitle, color: MB.ink)
                toggle("Paid boxes", on: r.paidBoxes, id: "boxes-" + r.storefront) { (on: Bool) in
                    var next: StorefrontRule = r
                    next.paidBoxes = on
                    ask(next, "Paid boxes \(on ? "open" : "close") in \(r.storefront).")
                }
                toggle("Selling looks from boxes", on: r.lookTrade, id: "looks-" + r.storefront) { (on: Bool) in
                    var next: StorefrontRule = r
                    next.lookTrade = on
                    ask(next, "Selling looks from boxes \(on ? "opens" : "closes") in \(r.storefront).")
                }
            }
        }
    }

    private func toggle(_ title: String, on: Bool, id: String, change: @escaping (Bool) -> Void) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(title).mbText(.caption, color: MB.inkSoft)
            MBSegmented(selection: Binding<Bool>(get: { on }, set: { (v: Bool) in if v != on { change(v) } }), items: [true, false],
                        title: { (v: Bool) -> String in v ? "On" : "Off" }, style: .range, label: title)
                .accessibilityIdentifier("admin-storefront-" + id)
        }
    }

    private func ask(_ rule: StorefrontRule, _ effect: String) {
        pending = PendingAction(title: "Change \(rule.storefront)?", message: effect, button: "Change", destructive: false, alwaysAsk: true) {
            Task { await save(rule) }
        }
    }

    private func load() async {
        guard let server = online.service as? SupabaseOnlineService else { return }
        do { rules = try await server.storefrontRules() } catch { failure = OnlineWords.friendly(error) }
    }

    private func save(_ rule: StorefrontRule) async {
        guard let server = online.service as? SupabaseOnlineService else { return }
        do {
            rules = try await server.adminSetStorefrontRule(rule)
            code = ""
            failure = nil
        } catch {
            failure = OnlineWords.friendly(error)
        }
    }
}
