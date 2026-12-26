import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct AnalystSummary: ScreenSummary {
    var name: String
    var personID: Int
    var faceKey: String?
    var wageText: String

    static func make(_ e: GameEngine) -> AnalystSummary? {
        guard let k = MarketMap.dataAnalyst(e.state), let id = Int(k.id) else { return nil }
        let staff: [JSONValue] = e.state.rest["office"]?["staff"].array ?? []
        let wage: Double = staff.first(where: { (v: JSONValue) -> Bool in v["role"].string == MarketMap.dataAnalystRole })?["wage"].double ?? 0
        return AnalystSummary(name: k.name, personID: id, faceKey: e.state.people[id]?.faceKey, wageText: e.homeCurrency.compact(wage))
    }
}

struct DataAnalystCard: View {
    @Environment(GameStore.self) var store
    @State private var hiring = false
    @State private var pending: PendingAction?
    @State private var leaving = false

    var body: some View {
        if let e = store.engine {
            let analyst: AnalystSummary? = store.summary("market.analyst") { AnalystSummary.make($0) } ?? nil
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let a = analyst {
                    hired(a)
                } else {
                    unhired(e)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .mbConfirm($pending)
            .navigationDestination(isPresented: $hiring) { AnalystHirePage().environment(store) }
            .animation(MBMotion.enter, value: analyst == nil)
        }
    }

    private func hired(_ a: AnalystSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                MBPortrait(face: a.faceKey.map { (k: String) -> MBArtKey in .face(k) }, name: a.name, mood: nil, size: .l, label: a.name,
                           state: leaving ? .leaving : .rest)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(a.name).mbText(.screenTitle, color: MB.ink)
                    Text("Data analyst \u{00B7} \(a.wageText) a month").mbText(.caption, color: MB.inkSoft)
                }
            }
            Text("Your market shares and forecasts are measured, not guessed.").mbText(.body, color: MB.ink)
            Button("Report on all companies") {
                let r = store.act { $0.orderAnalystReport(companyID: nil) }
                if case .refused(let why)? = r { store.show(why, tone: "warn") } else { store.show("Report sent to your inbox.", tone: "good") }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            Button("Let them go") {
                pending = PendingAction(title: "Let your data analyst go?", message: "Market shares and forecasts go back to guesses until you hire another. Their desk in the main office is freed.", button: "Let go", destructive: true) {
                    if store.act({ $0.fireDataAnalyst() }) == true {
                        withAnimation(MBMotion.exit) { leaving = true }
                        store.show("Your data analyst has left.", tone: "n")
                    } else {
                        store.show("You have no data analyst.", tone: "warn")
                    }
                }
            }
            .buttonStyle(MBQuietButtonStyle())
        }
    }

    @ViewBuilder private func unhired(_ e: GameEngine) -> some View {
        Text("Shares are your guess until you hire one.").mbText(.body, color: MB.inkSoft)
        Button("Find a data analyst") { hiring = true }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .accessibilityIdentifier("analyst-find")
    }
}

struct AnalystHirePage: View {
    @Environment(GameStore.self) var store
    @State private var candidates: [Int] = []
    @State private var picked: Int?

    var body: some View {
        MBScroll(lazy: false) {
            if let e = store.engine {
                content(e)
                    .padding(.bottom, MB.Space.xl)
            }
        }
        .mbScreen(title: "Hire a data analyst", subtitle: store.engine?.groupName ?? "")
    }

    @ViewBuilder private func content(_ e: GameEngine) -> some View {
        let cur: Currency = e.homeCurrency
        let market: Double = e.goingRate(for: .analyst)
        let people: [Person] = candidates.compactMap { e.state.people[$0] }.filter { $0.employerID == 0 }
        if MarketMap.dataAnalyst(e.state) != nil {
            PeopleHeadline(title: "You have a data analyst", line: "Your market shares and forecasts are measured, not guessed.")
        } else if people.isEmpty {
            HireSearchPage(headline: "You guess your market share today", line: "A data analyst measures it, and tells you who could lead.",
                           button: "Search", buttonID: "analyst-search", candidates: "None until you search",
                           search: { candidates = store.act { $0.dataAnalystCandidates().map(\.id) } ?? [] }) { EmptyView() }
        } else {
            HireCandidatesPage(people: people.map { face($0, e, cur, market) }, picked: $picked, offer: { (f: HireFace) -> Void in
                store.push(.hireTalk(HireRequest(post: .analyst, companyID: nil, personID: f.id, roleTitle: "Data analyst", onHired: { candidates = [] })))
            }) { _ in
                PeopleLink(icon: .magnifier, title: "Search again", id: "analyst-search") {
                    picked = nil
                    candidates = store.act { $0.dataAnalystCandidates().map(\.id) } ?? []
                }
            }
        }
    }

    private func face(_ p: Person, _ e: GameEngine, _ cur: Currency, _ market: Double) -> HireFace {
        let ask: Double = p.value("ask").isNull ? market : p.num("ask")
        let years: Double? = e.claimedExperienceYears(personID: p.id)
        return HireFace(id: p.id, name: p.name, face: p.faceKey, line: CandidateClaims.line(e, p), figures: [
            PeopleFigure(id: "analyst-ask", value: cur.amount(ask), caption: "asks a month"),
            PeopleFigure(id: "analyst-years", value: years.map { "\(Int(saturating: $0.rounded()))" } ?? "Not given", caption: "years of experience"),
        ])
    }
}
