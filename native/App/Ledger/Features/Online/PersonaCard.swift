import SwiftUI
import Businesses

extension Persona {
    var face: MBArtKey { MarketSeller.art(name) }

    var fromLine: String { "from " + company }

    var isServerPlayer: Bool { UUID(uuidString: id) != nil }

    var profile: PlayerProfile {
        PlayerProfile(id: id, code: "", displayName: name, avatarColour: AvatarCatalog.colour(for: name), countryCode: countryCode, level: nil, badges: [],
                      privacy: .everyone, companyCount: 1,
                      companies: [OnlineCompany(id: id + ":co", name: company, trade: trade, city: "", countryCode: countryCode, health: .steady)],
                      gameWeek: nil, tradesCompleted: nil, relation: .none)
    }
}

struct PersonaProfile: View {
    var persona: Persona

    var body: some View {
        if persona.isServerPlayer {
            PlayerProfileView(playerID: persona.id, knownName: persona.name)
        } else {
            PlayerProfileView(playerID: persona.id, preset: persona.profile)
        }
    }
}

struct PersonaCard: View {
    var persona: Persona
    var role: String = ""
    @Environment(GameStore.self) private var store
    @State private var open: Persona?

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            open = persona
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
        .mbSheet(item: $open, detent: .full) { (p: Persona) in
            PersonaProfile(persona: p).environment(store)
        }
    }
}
