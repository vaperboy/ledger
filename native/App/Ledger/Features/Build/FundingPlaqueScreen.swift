import SwiftUI
import GameCore
import Property

struct FundingPlaqueScreen: View {
    var placeID: String
    @Environment(GameStore.self) private var store
    @State private var plaque: CityPlaque?
    @State private var loaded = false
    @State private var failure: String?
    @State private var all = false

    private var look: PlayerLook { FundingLook.current }
    private var ink: Color { FundingColours.plaqueInk }

    var body: some View {
        LookPage(title: "The plaque", detail: plaque?.label ?? "") {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let plaque {
                    FundingPicture(kind: plaque.kind)
                    card(plaque)
                    HStack(spacing: MB.Space.s) {
                        if plaque.funders.count > 9 {
                            FundingButton(label: all ? "Show fewer" : "See all names", filled: false, id: "plaque-all") { all.toggle() }
                        }
                        ShareLink(item: words(plaque)) { FundingFace(label: "Share") }
                            .accessibilityIdentifier("plaque-share")
                    }
                } else if let failure {
                    BuildNote(text: failure)
                } else if loaded {
                    BuildNote(text: "No plaque here yet. It goes up when a project on this place is paid for.")
                } else {
                    MBSkeletonCard(kind: .hero)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("funding-plaque-page")
        .task { await load() }
    }

    private func load() async {
        do {
            plaque = try await CityShared.shared.service.fundingPlaque(place: placeID)
            loaded = true
        } catch {
            failure = FundingWords.refusal(error)
        }
    }

    private func name(_ n: CityPlaque.Name) -> String {
        if n.state { return "The government" }
        let shown: String = n.name ?? "A player"
        if n.mine { return "\(shown) (you)" }
        return n.computer ? "\(shown), computer-run" : shown
    }

    private func opened(_ p: CityPlaque) -> String {
        guard let at = p.readyAt else { return "Paid for by these funders." }
        let day: String = Date(timeIntervalSince1970: at).formatted(.dateTime.day().month(.wide))
        return at <= Date().timeIntervalSince1970 ? "Opened \(day). Built by these funders." : "Ready \(day). Paid for by these funders."
    }

    private func words(_ p: CityPlaque) -> String {
        "\(p.label): " + p.funders.prefix(5).map { "\(name($0)) \(FundingWords.percent($0.shareMille))" }.joined(separator: ", ")
    }

    private func card(_ p: CityPlaque) -> some View {
        let shown: [CityPlaque.Name] = all ? p.funders : Array(p.funders.prefix(9))
        let more: Int = p.total - shown.count
        return VStack(spacing: 0) {
            Text(p.label).mbText(.cardTitle, color: ink).accessibilityAddTraits(.isHeader)
            Text(opened(p)).mbText(.caption, color: ink).multilineTextAlignment(.center).padding(.bottom, MB.Space.s)
            LazyVStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.offset) { (i: Int, n: CityPlaque.Name) in
                    Rectangle().fill(ink.opacity(0.18)).frame(height: 1)
                    HStack(spacing: MB.Space.s) {
                        Text("\(i + 1)").mbText(.body, color: ink).frame(width: 30, alignment: .leading)
                        Text(name(n)).mbText(.bodyStrong, color: ink).lineLimit(2)
                        Spacer(minLength: MB.Space.s)
                        Text(FundingWords.percent(n.shareMille)).mbText(.bodyStrong, color: ink)
                    }
                    .padding(.vertical, MB.Space.xs)
                    .background(n.mine ? ink.opacity(0.1) : Color.clear)
                    .accessibilityElement(children: .combine)
                }
            }
            if more > 0 { Text("and \(more) more funders").mbText(.caption, color: ink).padding(.top, MB.Space.s) }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous)
            .fill(FundingColours.plaque))
        .accessibilityIdentifier("funding-plaque-card")
    }
}
