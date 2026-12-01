import SwiftUI
import GameCore
import Businesses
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
        return AnalystSummary(name: k.name, personID: id, faceKey: e.state.people[id]?.faceKey, wageText: e.homeCurrency.tidyShort(wage))
    }
}

struct DataAnalystCard: View {
    @Environment(GameStore.self) var store
    @State private var candidates: [Person] = []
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
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .mbConfirm($pending)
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
        if candidates.isEmpty {
            Button("Find a data analyst") { candidates = store.act { $0.dataAnalystCandidates() } ?? [] }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
        } else {
            CandidateHireList(people: candidates, emptyText: "") { p in
                let request = HireRequest(post: .analyst, companyID: nil, personID: p.id, roleTitle: "Data analyst", onHired: { candidates = [] })
                CandidateHireRow(person: p, currency: e.homeCurrency, subtitle: CandidateClaims.line(e, p), market: e.goingRate(for: .analyst), request: request)
            }
        }
    }
}
