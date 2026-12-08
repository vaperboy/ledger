import SwiftUI
import Businesses

extension Persona {
    var face: MBArtKey { MarketSeller.art(name) }

    var fromLine: String { "from " + company }

    var isServerPlayer: Bool { UUID(uuidString: id) != nil }
}

struct PersonaSheet: View {
    var persona: Persona
    var role: String
    var reliability: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(spacing: MB.Space.m) {
                MBPortrait(face: persona.face, name: persona.name, mood: nil, size: .l, label: persona.name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(persona.name).mbText(.cardTitle, color: MB.ink).lineLimit(2)
                    if !role.isEmpty { Text(role).mbText(.caption, color: MB.inkSoft) }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            VStack(spacing: 0) {
                SupplierFact(label: "Company", value: persona.company)
                SupplierFact(label: "Reliability", value: reliability.map { (r: Double) -> String in "\(Int(saturating: (r * 100).rounded()))% delivered" } ?? "Not tested yet",
                             tint: (reliability ?? 1) < 0.9 ? MB.caution : nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("persona-sheet")
    }
}

struct PersonaCard: View {
    var persona: Persona
    var role: String = ""
    var reliability: Double? = nil
    @Environment(GameStore.self) private var store
    @State private var player: Persona?
    @State private var person: Persona?

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            if persona.isServerPlayer { player = persona } else { person = persona }
        } label: {
            HStack(spacing: MB.Space.m) {
                MBPortrait(face: persona.face, name: persona.name, mood: nil, size: .m, label: persona.name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(persona.name).mbText(.name)
                    Text(role.isEmpty ? persona.fromLine : role + " \u{00B7} " + persona.fromLine).mbText(.caption)
                }
                Spacer(minLength: 0)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("persona-card")
        .mbSheet(item: $player, detent: .full) { (p: Persona) in
            PlayerProfileView(playerID: p.id, knownName: p.name).environment(store)
        }
        .mbSheet(item: $person, detent: .fit) { (p: Persona) in
            PersonaSheet(persona: p, role: role, reliability: reliability)
        }
    }
}
