import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

private struct BudgetPostID: Identifiable {
    let id: String
}

struct ExecutivePostsSummary: ScreenSummary {
    struct Post: Equatable, Sendable, Identifiable {
        var id: String
        var level: ManagerModel.ExecLevel
        var scope: String
        var city: String?
        var regionalID: Int?
        var personID: Int?
        var name: String?
        var face: String?
        var wage: Double
        var budget: Int
    }

    var posts: [Post]
    var limit: Double
    var hasMD: Bool
    var openCities: [String]
    var cityLabels: [String: String]
    var employer: String
    var currency: Currency
    var fee: Double
}

struct ExecutivePosts: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var chainID: Int?
    @State private var regionCity: String?
    @State private var candidates: [String: [Int]] = [:]
    @State private var pending: PendingAction?
    @State private var sheet: Sheet?
    @State private var budgetPost: BudgetPostID?

    enum Sheet: Identifiable {
        case limit, region
        var id: String { self == .limit ? "limit" : "region" }
    }

    private static let limits: [Double] = [0, 250_000, 1_000_000, 5_000_000, 20_000_000]

    private static func build(_ engine: GameEngine, _ chainID: Int?) -> ExecutivePostsSummary {
        let cur: Currency = engine.homeCurrency
        let live: [Company] = engine.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
        var labels: [String: String] = [:]
        func person(_ rec: JSONValue) -> (Int?, String?, String?) {
            if rec.isNull { return (nil, nil, nil) }
            let p: Person? = engine.state.people[rec["npc"].int]
            return (p?.id, p?.name, p?.faceKey)
        }
        var posts: [ExecutivePostsSummary.Post] = []
        var open: [String] = []
        let employer: String
        if let cid = chainID {
            let ch: JSONValue = engine.state.rest["chains"]?.array.first { $0["id"].int == cid } ?? .null
            let name: String = ch["name"].string
            employer = name.isEmpty ? "your chain" : name
            let regs: [JSONValue] = engine.regionalManagers
            let ceo: (Int?, String?, String?) = person(ch["ceo56"])
            posts.append(ExecutivePostsSummary.Post(id: "ceo", level: .ceo56, scope: "chain", city: nil, regionalID: nil, personID: ceo.0, name: ceo.1, face: ceo.2,
                                                    wage: ch["ceo56"]["wage"].double, budget: Budget.of(ch["ceo56"]).rawValue))
            let mgr: JSONValue? = regs.first { $0["scope"].string == "chain:\(cid)" }
            let cm: (Int?, String?, String?) = person(mgr ?? .null)
            posts.append(ExecutivePostsSummary.Post(id: "cm", level: .chainmgr, scope: "chain", city: nil, regionalID: mgr?["id"].int, personID: cm.0, name: cm.1, face: cm.2,
                                                    wage: mgr?["wage"].double ?? 0, budget: Budget.of(mgr ?? .null).rawValue))
            let cities: [String] = Set(live.filter { (c: Company) -> Bool in !c.value("chain").isNull && c.value("chain").int == cid }.map { (c: Company) -> String in c.cityID }).sorted()
            for city in cities {
                labels[city] = live.first { (c: Company) -> Bool in c.cityID == city }.map { engine.cityName($0) } ?? city
                if let r = regs.first(where: { $0["scope"].string == "chain:\(cid):\(city)" }) {
                    let pr: (Int?, String?, String?) = person(r)
                    posts.append(ExecutivePostsSummary.Post(id: "rg\(city)", level: .region, scope: "region \u{00B7} \(labels[city] ?? city)", city: city, regionalID: r["id"].int,
                                                            personID: pr.0, name: pr.1, face: pr.2, wage: r["wage"].double, budget: Budget.of(r).rawValue))
                } else {
                    open.append(city)
                }
            }
        } else {
            employer = engine.groupOfficeEmployer
            let md: JSONValue = engine.groupManagingDirector
            let pm: (Int?, String?, String?) = person(md)
            posts.append(ExecutivePostsSummary.Post(id: "md", level: .md, scope: "group", city: nil, regionalID: nil, personID: pm.0, name: pm.1, face: pm.2,
                                                    wage: md["wage"].double, budget: Budget.of(md).rawValue))
        }
        return ExecutivePostsSummary(posts: posts, limit: engine.state.rest["group"]?["big"].double ?? 0, hasMD: !engine.groupManagingDirector.isNull, openCities: open, cityLabels: labels,
                                     employer: employer, currency: cur, fee: ManagerModel.searchFee(currency: cur))
    }

    var body: some View {
        let cid: Int? = chainID
        let summary: ExecutivePostsSummary? = store.summary("exec.\(cid ?? -1)") { (e: GameEngine) -> ExecutivePostsSummary in Self.build(e, cid) }
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(chainID == nil ? "Group management" : "Chain management").mbText(.cardTitle)
            if let s = summary {
                ForEach(s.posts) { (p: ExecutivePostsSummary.Post) in
                    row(p, s)
                    if p.id != s.posts.last?.id { Divider().overlay(MB.hair) }
                }
                if chainID != nil, !s.openCities.isEmpty {
                    Button { sheet = .region } label: { MBRow(title: "Add a regional manager", chevron: true) }.buttonStyle(MBRowButtonStyle())
                }
                if chainID == nil, s.hasMD {
                    Button { sheet = .limit } label: {
                        MBRow(title: "Deals above \(s.limit > 0 ? s.currency.tidyShort(s.limit) : "any size") always come to you", chevron: true)
                    }.buttonStyle(MBRowButtonStyle())
                }
            }
        }
        .padding(MB.Space.l)
        .mbCard()
        .mbConfirm($pending)
        .mbSheet(item: $sheet, title: { _ in "Group limit" }, detent: .fit) { (kind: Sheet) in
            if let s = summary { picker(kind, s).environment(store) }
        }
        .mbSheet(item: $budgetPost, title: { _ in "Budget" }, detent: .fit) { (post: BudgetPostID) in
            if let s = summary, let p = s.posts.first(where: { $0.id == post.id }) { budgetSheet(p).environment(store) }
        }
    }

    @ViewBuilder private func picker(_ kind: Sheet, _ s: ExecutivePostsSummary) -> some View {
        VStack(spacing: 0) {
            switch kind {
            case .limit:
                ForEach(Self.limits, id: \.self) { (v: Double) in
                    let amt: Double = s.currency.scaledPrice(v)
                    Button {
                        _ = store.settle(store.act { $0.setGroupLimit(v == 0 ? 0 : amt) }, v == 0 ? "No group limit." : "Deals above \(s.currency.tidyShort(amt)) come to you.", same: "That limit is already set.")
                        sheet = nil
                    } label: { MBRow(title: v == 0 ? "No limit set" : s.currency.tidyShort(amt)) }
                        .buttonStyle(MBRowButtonStyle())
                }
            case .region:
                ForEach(s.openCities, id: \.self) { (city: String) in
                    Button {
                        regionCity = city
                        sheet = nil
                        pending = searchAction(.region, s, title: "a regional manager")
                    } label: { MBRow(title: s.cityLabels[city] ?? city) }
                        .buttonStyle(MBRowButtonStyle())
                }
            }
        }
    }

    private func budgetSheet(_ p: ExecutivePostsSummary.Post) -> some View {
        let name: String = p.name ?? p.level.title
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBSlider(value: Binding<Double>(get: { Double(p.budget) }, set: { (v: Double) in
                guard let b = Budget(rawValue: Int(v.rounded())), b.rawValue != p.budget else { return }
                _ = store.settle(store.act { $0.setExecutiveBudget(p.level, chainID: chainID, regionalID: p.regionalID, budget: b) }, "\(name): budget \(b.title.lowercased()).", same: "That budget is set already.")
            }), range: 0...2, step: 1, marks: [MBSliderMark(value: 0, label: "Tight"), MBSliderMark(value: 1, label: "Normal"), MBSliderMark(value: 2, label: "Free")], label: "Budget")
        }
    }

    private func searchAction(_ level: ManagerModel.ExecLevel, _ s: ExecutivePostsSummary, title: String) -> PendingAction {
        let fee: String = s.currency.tidyShort(s.fee)
        let key: String = level == .region ? "rg\(regionCity ?? "")" : (s.posts.first(where: { $0.level == level })?.id ?? "")
        return PendingAction(title: "Pay for an executive search?", message: "Cost: \(fee), not refunded. Benefit: a shortlist for \(title). Risk: none may suit.",
                             button: "Search for \(fee)", amount: s.fee, currency: s.currency, tone: .info, icon: "magnifyingglass") {
            if let list = store.act({ $0.searchExecutive(level) }) ?? nil {
                candidates[key] = list.map { $0.id }
                MBHaptics.play(.tick)
            } else {
                MBHaptics.play(.refuse)
                store.show("Not enough cash for the search.", tone: "warn")
            }
        }
    }

    private func row(_ p: ExecutivePostsSummary.Post, _ s: ExecutivePostsSummary) -> some View {
        let title: String = (p.level == .md ? "Group managing director" : p.level.title).tidyText
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.m) {
                SeatPortrait(personID: p.personID, face: p.face, mood: nil, size: .m)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(p.name ?? "Vacant").mbText(.name, color: p.personID == nil ? MB.inkSoft : MB.ink)
                    Text("\(title) \u{00B7} \(p.scope)".tidyText).mbText(.caption, color: MB.inkSoft)
                    Text((p.personID == nil ? "Would be employed by " : "Employed by ") + s.employer).mbText(.caption)
                    if p.personID == nil { Text(p.level.text.tidyMoney).mbText(.caption).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: MB.Space.s)
                if p.personID != nil { MBMoney(amount: p.wage, currency: s.currency, role: .rowFigure, kind: .cost) }
            }
            if let pid = p.personID {
                HStack(spacing: MB.Space.s) {
                    MBChip(title: "Budget \u{00B7} \(title)") { budgetPost = BudgetPostID(id: p.id) }
                    GroupRewardMenu(engine: engine, personID: pid, name: p.name ?? "")
                }
                MBHoldButton(title: "Hold to let go", doneTitle: "Let go", tone: .danger) {
                    let ok: Bool = store.act { $0.releaseExecutive(p.level, chainID: chainID, regionalID: p.regionalID) } ?? false
                    MBHaptics.play(.refuse)
                    store.show(ok ? "Let go. Severance is paid." : "They had already left.", tone: ok ? "n" : "warn")
                }
            } else {
                Button("Executive search \u{00B7} \(s.currency.tidyShort(s.fee))") {
                    pending = searchAction(p.level, s, title: title.lowercased())
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                shortlist(p, s)
            }
        }
        .padding(.vertical, MB.Space.s)
    }

    @ViewBuilder private func shortlist(_ p: ExecutivePostsSummary.Post, _ s: ExecutivePostsSummary) -> some View {
        if let ids = candidates[p.id], !ids.isEmpty {
            let people: [Person] = ids.compactMap { engine.state.people[$0] }
            CandidateHireList(people: people, emptyText: "Everyone on the shortlist has taken another job. Search again.") { (c: Person) in
                let request = HireRequest(post: .executive(p.level), companyID: nil, chainID: chainID, city: p.city ?? regionCity, personID: c.id, roleTitle: p.level.title,
                                          joinsInPlace: true, onHired: { candidates[p.id] = nil; regionCity = nil })
                CandidateHireRow(person: c, currency: s.currency, subtitle: CandidateClaims.line(engine, c), market: engine.goingRate(for: .executive(p.level)), request: request)
            }
        }
    }
}
