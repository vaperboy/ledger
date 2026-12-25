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
        var flag: String
        var city: String
        var costText: String
        var cost: Double
        var weeks: Int
        var payAgainstHome: Double
        var note: String
        var blocked: String?
        var affordable: Bool { blocked == nil }
        var hasDesk: Bool
        var currencyCode: String
        var id: String { code }

        var line: String {
            let pay: String = abs(payAgainstHome) < 0.05 ? "pay like home"
                : "pay \(Figures.percent(abs(payAgainstHome), decimals: 0)) \(payAgainstHome > 0 ? "higher" : "lower")"
            return "\(costText) to start \u{00B7} \(pay)" + (note.isEmpty ? "" : " \u{00B7} " + note)
        }
    }

    var found: Bool
    var companyName: String
    var weakBrand: Bool
    var liquid: Double
    var homeCurrencyCode: String
    var nameCarried: Double
    var trialKey: String
    var options: [OptionLine]

    static func ranked(_ options: [OptionLine], weekly: [String: Double]) -> [OptionLine] {
        guard options.allSatisfy({ (o: OptionLine) -> Bool in weekly[o.code] != nil }) else {
            return options.sorted { (a: OptionLine, b: OptionLine) -> Bool in a.cost < b.cost }
        }
        return options.sorted { (a: OptionLine, b: OptionLine) -> Bool in (weekly[a.code] ?? 0) > (weekly[b.code] ?? 0) }
    }

    static func shown(_ ranked: [OptionLine], chosen: String?, all: Bool) -> [OptionLine] {
        if all { return ranked }
        var top: [OptionLine] = Array(ranked.prefix(3))
        if let picked = ranked.first(where: { (o: OptionLine) -> Bool in o.code == chosen }), !top.contains(picked) { top.append(picked) }
        return top
    }

    static func monthly(_ weekly: Double) -> Double { weekly * 52 / 12 }

    static func blocked(_ e: GameEngine, companyID: Int, countryCode: String) -> String? {
        switch e.quoteExpansionContract(companyID: companyID, countryCode: countryCode) {
        case .success(let q): return q.signBlock == .notEnoughCash ? q.signBlock?.message : nil
        case .failure: return nil
        }
    }

    static func make(_ e: GameEngine, companyID: Int) -> AbroadSummary {
        guard let co = e.state.company(companyID), co.status == .open else {
            return AbroadSummary(found: false, companyName: "", weakBrand: false, liquid: 0, homeCurrencyCode: "", nameCarried: 0, trialKey: "", options: [])
        }
        let liquid = Payments.liquid(e.state)
        let have = Set(Abroad.foreignCountries(e.state))
        let homePay: Double = e.homeCountry.medianMonthlyWage * e.homeCurrency.rate
        let options = e.abroadOptions(companyID: companyID).map { (o: Abroad.Option) -> OptionLine in
            let cur = e.context.currency(o.countryCode, e.state)
            let country = e.data.countries[o.countryCode]
            let pay: Double = (country?.medianMonthlyWage ?? 0) * cur.rate
            return OptionLine(
                code: o.countryCode,
                name: o.name,
                flag: country?.flag ?? "",
                city: country?.cities.first?.name ?? o.name,
                costText: cur.compact(o.estimatedStartCost),
                cost: o.estimatedStartCost,
                weeks: Int(o.registrationWeeks),
                payAgainstHome: homePay > 0 && pay > 0 ? pay / homePay - 1 : 0,
                note: have.contains(o.countryCode) ? "You operate here" : (o.hasDesk ? "Head-office desk" : ""),
                blocked: AbroadSummary.blocked(e, companyID: companyID, countryCode: o.countryCode),
                hasDesk: o.hasDesk,
                currencyCode: cur.country.code
            )
        }
        return AbroadSummary(
            found: true,
            companyName: co.name,
            weakBrand: co.reputation < Abroad.minimumReputation,
            liquid: liquid,
            homeCurrencyCode: e.homeCurrency.country.code,
            nameCarried: e.abroadNameCarried(companyID: companyID),
            trialKey: "\(e.state.seed).\(e.state.week).\(companyID)",
            options: options
        )
    }
}

@MainActor
private enum AbroadTrialKeep {
    static var there: [String: [String: Double]] = [:]
    static var home: [String: Double] = [:]
}

struct AbroadOptionsView: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var chosen: String?
    @State private var showsInfo = false
    @State private var showsAll = false
    @State private var showsMore = false
    @State private var weekly: [String: Double] = [:]
    @State private var weeklyHome: Double?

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
        .mbScreen(title: "Expand abroad", subtitle: summary?.companyName ?? "", accent: MBAccent.brass, showsBack: true)
        .mbSheet(isPresented: $showsInfo, title: "Expanding abroad", detent: .card) {
            Text("\(summary?.companyName ?? "")'s brand carries over in part. Each country sets new rules from time to time; a head-office desk for that country handles them. Without one, a late change is fined.")
                .mbText(.body, color: MB.inkSoft)
                .padding(MB.Space.m)
        }
        .task(id: summary?.trialKey ?? "") { await estimate() }
    }

    private func estimate() async {
        guard let s = summary, s.found else { return }
        weekly = AbroadTrialKeep.there[s.trialKey] ?? [:]
        weeklyHome = AbroadTrialKeep.home[s.trialKey]
        for o in AbroadSummary.ranked(s.options, weekly: [:]) where weekly[o.code] == nil {
            guard let trial = store.engine?.abroadTrial(companyID: companyID, countryCode: o.code) else {
                weekly[o.code] = 0
                continue
            }
            if weeklyHome == nil {
                let home: Double = await Task.detached(priority: .utility) { trial.weeklyHome() }.value
                guard !Task.isCancelled else { return }
                weeklyHome = home
                AbroadTrialKeep.home[s.trialKey] = home
            }
            let there: Double = await Task.detached(priority: .utility) { trial.weeklyThere() }.value
            guard !Task.isCancelled else { return }
            withAnimation(MBMotion.fade) { weekly[o.code] = there }
            AbroadTrialKeep.there[s.trialKey] = weekly
        }
    }

    private func content(_ s: AbroadSummary, _ e: GameEngine) -> some View {
        let cur: Currency = e.homeCurrency
        let ranked: [AbroadSummary.OptionLine] = AbroadSummary.ranked(s.options, weekly: weekly)
        let done: Int = s.options.filter { (o: AbroadSummary.OptionLine) -> Bool in weekly[o.code] != nil }.count
        let complete: Bool = done == s.options.count
        let selected: String? = chosen ?? ranked.first?.code
        let picked: AbroadSummary.OptionLine? = s.options.first { (o: AbroadSummary.OptionLine) -> Bool in o.code == selected }
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            MBArt(.file("ground.bank"))
                .frame(maxWidth: .infinity)
                .frame(height: 190)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(headline(ranked, complete: complete)).mbText(.pageTitle, color: MB.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if !complete {
                    Text("Working out each country: \(done) of \(s.options.count)").mbText(.caption, color: MB.inkSoft)
                }
            }

            if s.weakBrand {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    MBStatusPill(text: "Brand too weak", state: .tight)
                    Text("Build \(s.companyName)'s reputation at home first. A new company starts low, so this usually clears after its first weeks of trading.")
                        .mbText(.body, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
            }

            countries(s, ranked, selected: selected, cur: cur)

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
    }

    private func headline(_ ranked: [AbroadSummary.OptionLine], complete: Bool) -> String {
        guard let best = ranked.first else { return "Nowhere to go yet" }
        guard complete else { return "Where to?" }
        return (weekly[best.code] ?? 0) > 0 ? "\(best.name) suits you best" : "\(best.name) would lose least"
    }

    @ViewBuilder private func countries(_ s: AbroadSummary, _ ranked: [AbroadSummary.OptionLine], selected: String?, cur: Currency) -> some View {
        if s.options.isEmpty {
            MBEmptyState.nothingYet(title: "This trade cannot be opened in any other country.")
        } else {
            LazyVStack(spacing: 0) {
                ForEach(AbroadSummary.shown(ranked, chosen: selected, all: showsAll)) { (o: AbroadSummary.OptionLine) in
                    MBHairline()
                    countryRow(o, selected: selected == o.code, cur: cur)
                }
                if s.options.count > 3 {
                    MBHairline()
                    Button(showsAll ? "Fewer countries" : "All \(s.options.count) countries") {
                        withAnimation(MBMotion.enter) { showsAll.toggle() }
                    }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("abroad-all")
                }
            }
        }
    }

    private func countryRow(_ o: AbroadSummary.OptionLine, selected: Bool, cur: Currency) -> some View {
        let month: Double? = weekly[o.code].map { (w: Double) -> Double in AbroadSummary.monthly(w) }
        return Button {
            withAnimation(MBMotion.enter) { chosen = o.code }
            MBHaptics.play(.select)
            MBSound.play(.select)
        } label: {
            MBRow(title: o.name, subtitle: o.line, leading: {
                Text(o.flag).font(MBFont.fixed(size: 24, weight: 400)).accessibilityHidden(true)
            }, trailing: {
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    if let month {
                        Text((month < 0 ? "-" : "+") + cur.compact(abs(month))).mbText(.rowFigure, color: month < 0 ? MB.loss : MB.gain)
                        Text("a month").mbText(.caption, color: MB.inkSoft)
                    } else {
                        Text("\u{2026}").mbText(.rowFigure, color: MB.inkSoft)
                    }
                }
            })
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
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("abroad-country-\(o.code)")
    }

    private func earnings(_ there: Double?, _ cur: Currency, _ name: String) -> (String, String) {
        guard let there, let home = weeklyHome else { return ("Working out what it earns", "Trial runs at home and in \(name)") }
        func week(_ v: Double, _ place: String) -> String { "\(v < 0 ? "loses" : "makes") \(cur.compact(abs(v))) a week \(place)" }
        let detail: String = "Left to run itself it " + week(there, "there") + " and " + week(home, "at home")
        let gap: Double = there - home
        if abs(gap) <= max(1, abs(home) * 0.02) { return ("About the same as at home", detail) }
        return ("\(cur.compact(abs(gap))) a week \(gap > 0 ? "better" : "worse") than at home", detail)
    }

    @ViewBuilder private func facts(_ f: AbroadFacts, _ cur: Currency, _ name: String, _ code: String) -> some View {
        let words: (String, String) = earnings(weekly[code], cur, name)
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

    private func fact(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure, color: MB.ink).lineLimit(1)
            Text(caption).mbText(.caption, color: MB.inkSoft).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func factCells(_ s: AbroadSummary, _ o: AbroadSummary.OptionLine) -> some View {
        fact(o.costText, "to start")
        fact(Figures.percentPoints(s.nameCarried, decimals: 0), "know your name")
        fact(Figures.counted(o.weeks, "week", "weeks"), "to open")
    }

    private func detail(_ s: AbroadSummary, _ e: GameEngine, _ o: AbroadSummary.OptionLine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: MB.Space.m) { factCells(s, o) }
                VStack(alignment: .leading, spacing: MB.Space.m) { factCells(s, o) }
            }
            .mbCard()

            Button { store.push(.contractDeal(.expansion(company: companyID, country: o.code))) } label: {
                Text("Pick a place in \(o.city)").frame(maxWidth: .infinity)
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(s.weakBrand || !o.affordable)
            .accessibilityIdentifier("abroad-register")

            if s.weakBrand {
                Text("Build the brand's reputation at home first.").mbText(.caption, color: MB.inkSoft)
                    .accessibilityIdentifier("abroad-blocked")
            } else if !o.affordable {
                Text("Not enough money for the deposit and share capital yet.")
                    .mbText(.caption, color: MB.caution)
                    .accessibilityIdentifier("abroad-blocked")
            }

            Button(showsMore ? "Hide the details" : "About \(o.name)") { withAnimation(MBMotion.enter) { showsMore.toggle() } }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("abroad-more")

            if showsMore { more(s, e, o) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func more(_ s: AbroadSummary, _ e: GameEngine, _ o: AbroadSummary.OptionLine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBRow(title: "Cash and savings", subtitle: "Registration and share capital come from this.") {
                Text(e.homeCurrency.compact(s.liquid)).mbText(.rowFigure, color: MB.ink)
            }
            if let f = e.abroadFacts(companyID: companyID, countryCode: o.code) { facts(f, e.homeCurrency, o.name, o.code) }
            MBRow(title: "Registration about \(Figures.counted(o.weeks, "week", "weeks"))",
                  subtitle: o.hasDesk ? "Your head-office desk there speeds registration up." : "Slower without a head-office desk there.") {
                MBIconView(.hourglass, size: 20, color: MB.inkSoft)
            }
            MBRow(title: "Cost about \(o.costText)",
                  subtitle: o.affordable ? "A deposit today, the rest over time." : "The deposit is more than you have today.") {
                MBIconView(o.affordable ? .check : .warning, size: 20, color: o.affordable ? MB.gain : MB.caution)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}
