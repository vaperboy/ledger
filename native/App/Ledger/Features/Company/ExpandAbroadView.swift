import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Simulation

struct AbroadSummary: ScreenSummary {
    struct OptionLine: Equatable, Sendable, Identifiable {
        var code: String
        var name: String
        var costText: String
        var cost: Double
        var weeks: Int
        var note: String
        var blocked: String?
        var affordable: Bool { blocked == nil }
        var hasDesk: Bool
        var currencyCode: String
        var id: String { code }
    }

    var found: Bool
    var companyName: String
    var weakBrand: Bool
    var liquid: Double
    var homeCurrencyCode: String
    var options: [OptionLine]

    static func blocked(_ e: GameEngine, companyID: Int, countryCode: String) -> String? {
        switch e.quoteExpansionContract(companyID: companyID, countryCode: countryCode) {
        case .success(let q): return q.signBlock == .notEnoughCash ? q.signBlock?.message : nil
        case .failure: return nil
        }
    }

    static func make(_ e: GameEngine, companyID: Int) -> AbroadSummary {
        guard let co = e.state.company(companyID), co.status == .open else {
            return AbroadSummary(found: false, companyName: "", weakBrand: false, liquid: 0, homeCurrencyCode: "", options: [])
        }
        let liquid = Payments.liquid(e.state)
        let have = Set(Abroad.foreignCountries(e.state))
        let options = e.abroadOptions(companyID: companyID).map { (o: Abroad.Option) -> OptionLine in
            let cur = e.context.currency(o.countryCode, e.state)
            return OptionLine(
                code: o.countryCode,
                name: o.name,
                costText: cur.compact(o.estimatedStartCost),
                cost: o.estimatedStartCost,
                weeks: Int(o.registrationWeeks),
                note: have.contains(o.countryCode) ? "You operate here" : (o.hasDesk ? "Head-office desk" : ""),
                blocked: AbroadSummary.blocked(e, companyID: companyID, countryCode: o.countryCode),
                hasDesk: o.hasDesk,
                currencyCode: cur.country.code
            )
        }
        return AbroadSummary(
            found: true,
            companyName: co.name,
            weakBrand: co.reputation < 35,
            liquid: liquid,
            homeCurrencyCode: e.homeCurrency.country.code,
            options: options
        )
    }
}

struct AbroadOptionsView: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var chosen: String?
    @State private var showsInfo = false
    @State private var compared: [String: AbroadComparison] = [:]

    init(companyID: Int, country: String? = nil) {
        self.companyID = companyID
        _chosen = State(initialValue: country)
    }

    private var summary: AbroadSummary? {
        store.summary("abroad.\(companyID)") { (e: GameEngine) -> AbroadSummary in AbroadSummary.make(e, companyID: companyID) }
    }

    var body: some View {
        MBScroll {
            if let s = summary, s.found, let e = store.engine {
                content(s, e)
            } else {
                MBEmptyState.nothingFound(title: "This company is no longer open, so it cannot expand.")
            }
        }
        .mbScreen(title: "Where to?", subtitle: summary.map { "Pick the country for \($0.companyName)" } ?? "", accent: MBAccent.brass, showsBack: true)
        .mbSheet(isPresented: $showsInfo, title: "Expanding abroad") {
            Text("\(summary?.companyName ?? "")'s brand carries over in part. Each country sets new rules from time to time; a head-office desk for that country handles them. Without one, a late change is fined.")
                .mbText(.body, color: MB.inkSoft)
                .padding(MB.Space.m)
        }
    }

    private func content(_ s: AbroadSummary, _ e: GameEngine) -> some View {
        let cur = e.homeCurrency
        let picked = s.options.first { $0.code == chosen }
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBHeroFigure(label: "Cash and savings", amount: s.liquid, currency: cur, unit: s.homeCurrencyCode, delta: nil,
                         deltaCaption: "Registration and share capital come from this.")
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()

            if s.weakBrand {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    MBStatusPill(text: "Brand too weak", state: .tight)
                    Text("Build \(s.companyName)'s reputation at home first. A new company starts low, so this usually clears after its first weeks of trading.")
                        .mbText(.body, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
            }

            VStack(alignment: .leading, spacing: 0) {
                if s.options.isEmpty {
                    MBEmptyState.nothingYet(title: "This trade cannot be opened in any other country.")
                } else {
                    ForEach(s.options) { o in
                        countryRow(o, selected: chosen == o.code)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()

            if let p = picked {
                detail(s, e, p)
                    .id(p.code)
                    .transition(.mbCard)
            }

            HStack(alignment: .center, spacing: MB.Space.s) {
                Text("Part of your good name and how well known you are comes with you.")
                    .mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: 0)
                MBRoundButton(icon: .info, label: "Expanding abroad") { showsInfo = true }
            }
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.bottom, MB.Space.m)
    }

    private func countryRow(_ o: AbroadSummary.OptionLine, selected: Bool) -> some View {
        Button {
            withAnimation(MBMotion.enter) { chosen = o.code }
            MBHaptics.play(.select)
            MBSound.play(.select)
        } label: {
            MBRow(title: o.name, subtitle: "\(o.weeks.weeksText) to register" + (o.note.isEmpty ? "" : " · " + o.note)) {
                Text(o.costText).mbText(.rowFigure, color: o.affordable ? MB.ink : MB.caution)
            }
            .padding(MB.Space.s)
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: MB.Radius.card)
                    .fill(selected ? MB.selectedTop : Color.clear)
                    .overlay {
                        RoundedRectangle(cornerRadius: MB.Radius.card)
                            .strokeBorder(selected ? MB.selectedEdge : Color.clear, lineWidth: MB.Stroke.hair)
                    }
            }
            .animation(MBMotion.enter, value: selected)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("abroad-country-\(o.code)")
    }

    private func compare(_ code: String) async {
        guard compared[code] == nil, let trial = store.engine?.abroadTrial(companyID: companyID, countryCode: code) else { return }
        let result: AbroadComparison = await Task.detached(priority: .userInitiated) { trial.run() }.value
        guard !Task.isCancelled else { return }
        withAnimation(MBMotion.fade) { compared[code] = result }
    }

    private func earnings(_ c: AbroadComparison?, _ cur: Currency, _ name: String) -> (String, String) {
        guard let c else { return ("Working out what it earns", "Trial runs at home and in \(name)") }
        func weekly(_ v: Double, _ place: String) -> String { "\(v < 0 ? "loses" : "makes") \(cur.compact(abs(v))) a week \(place)" }
        let detail: String = "Left to run itself it " + weekly(c.weeklyThere, "there") + " and " + weekly(c.weeklyHome, "at home")
        let gap: Double = c.weeklyThere - c.weeklyHome
        if abs(gap) <= max(1, abs(c.weeklyHome) * 0.02) { return ("About the same as at home", detail) }
        return ("\(cur.compact(abs(gap))) a week \(gap > 0 ? "better" : "worse") than at home", detail)
    }

    @ViewBuilder private func facts(_ f: AbroadFacts, _ cur: Currency, _ name: String, _ code: String) -> some View {
        let words: (String, String) = earnings(compared[code], cur, name)
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(words.0).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            Text(words.1).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        MBRow(title: "Profit tax", subtitle: "Home rate, on all your profit", leading: { EmptyView() }, trailing: {
            Text(Figures.percent(f.profitTax, decimals: 0)).mbText(.rowFigure, color: MB.ink)
        })
        MBRow(title: "Average pay a month", subtitle: "At home \(cur.compact(f.payHome))", leading: { EmptyView() }, trailing: {
            Text(cur.compact(f.payThere)).mbText(.rowFigure, color: MB.ink)
        })
        MBRow(title: "Currency", subtitle: f.currencyCode == f.homeCurrencyCode ? "Same as at home" : "Money moves with the exchange rate", leading: { EmptyView() }, trailing: {
            Text(f.currencyCode).mbText(.rowFigure, color: MB.ink)
        })
        ForEach(f.requirements) { (r: AbroadRequirement) in requirement(r, cur) }
    }

    private func requirement(_ r: AbroadRequirement, _ cur: Currency) -> some View {
        let title: String
        let detail: String
        switch r.kind {
        case .reputation:
            title = "Good name at home"
            detail = "\(Int(saturating: r.have.rounded())) of \(Int(saturating: r.need)) needed"
        case .money:
            title = "Money to start"
            detail = "\(cur.compact(r.need)) needed"
        case .desk:
            title = "A desk at head office"
            detail = "Opens faster and avoids late fines"
        }
        return MBRow(title: title, subtitle: detail, leading: { MBIconView(r.met ? .check : .warning, size: MB.Icon.m, color: r.met ? MB.gain : MB.caution) }, trailing: {
            Text(r.met ? "Ready" : "Missing").mbText(.caption, color: r.met ? MB.gain : MB.caution)
        })
    }

    private func detail(_ s: AbroadSummary, _ e: GameEngine, _ o: AbroadSummary.OptionLine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Open in \(o.name)").mbText(.cardTitle, color: MB.ink)
            if let f = e.abroadFacts(companyID: companyID, countryCode: o.code) { facts(f, e.homeCurrency, o.name, o.code) }
            MBRow(title: "Registration about \(Figures.counted(o.weeks, "week", "weeks"))",
                  subtitle: o.hasDesk ? "Your head-office desk there speeds registration up." : "Slower without a head-office desk there.") {
                MBIconView(.hourglass, size: 20, color: MB.inkSoft)
            }
            MBRow(title: "Cost about \(o.costText)",
                  subtitle: o.affordable ? "A deposit today, the rest over time." : "The deposit is more than you have today.") {
                MBIconView(o.affordable ? .check : .warning, size: 20, color: o.affordable ? MB.gain : MB.caution)
            }
            Button("Register in \(o.name)") { store.push(.contractDeal(.expansion(company: companyID, country: o.code))) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(s.weakBrand || !o.affordable)
                .accessibilityIdentifier("abroad-register")
            if s.weakBrand {
                Text("Build the brand's reputation at home first.").mbText(.caption, color: MB.inkSoft)
            } else if !o.affordable {
                Text("Not enough money for the deposit and share capital yet.")
                    .mbText(.caption, color: MB.caution)
                    .accessibilityIdentifier("abroad-blocked")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .task(id: o.code) { await compare(o.code) }
    }
}
