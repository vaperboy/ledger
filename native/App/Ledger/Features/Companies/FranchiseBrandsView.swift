import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct FranchiseShelfSummary: ScreenSummary {
    struct Line: Equatable, Identifiable, Sendable {
        var id: String
        var brand: FranchiseBrands.Brand
        var steps: [FranchiseBrands.Step]
        var status: String
        var answerWeeks: Int
        var openWeeks: Int
        var open: Bool
        var why: String
        var entryText: String
        var royaltyText: String
        var agreedText: String
    }

    struct Group: Equatable, Identifiable, Sendable {
        var id: String
        var name: String
        var lines: [Line]
    }

    var lines: [Line]
    var groups: [Group]
    var cheapest: Double

    static func make(_ e: GameEngine) -> FranchiseShelfSummary {
        let cur: Currency = e.homeCurrency
        let week: Int = e.state.week
        let built: [Line] = e.franchiseBrands().map { (b: FranchiseBrands.Brand) -> Line in
            let a = e.franchiseApplication(b.id)
            let sx = e.franchiseStatus(b)
            let agreed = e.franchiseAgreedTerms(b.id)
            let agreedText: String = agreed.map { (t: FranchiseBrands.Terms) -> String in
                "Terms agreed. Entry fee \(cur.tidyShort(t.fee)), royalty \(Currency.percent(t.royalty, decimals: 1))."
            } ?? ""
            return Line(id: b.id, brand: b, steps: e.franchiseeSteps(b), status: a["st"].string, answerWeeks: max(1, a["due"].int - week),
                        openWeeks: max(0, a["exp"].int - week), open: sx.ok, why: sx.why, entryText: cur.tidyShort(e.franchiseEntryFee(b)),
                        royaltyText: Currency.percent(b.royalty, decimals: 1), agreedText: agreedText)
        }
        let names: [String: String] = Dictionary(uniqueKeysWithValues: Set(built.map { $0.brand.tradeID }).map { ($0, e.data.catalog[$0]?.name ?? $0) })
        let groups: [Group] = names.keys.sorted { (names[$0] ?? $0) < (names[$1] ?? $1) }.map { (t: String) -> Group in
            Group(id: t, name: names[t] ?? t, lines: built.filter { $0.brand.tradeID == t })
        }
        let cheapest: Double = built.map { e.franchiseEntryFee($0.brand) }.min() ?? 0
        return FranchiseShelfSummary(lines: built, groups: groups, cheapest: cheapest)
    }
}

private struct FranchiseApplyDraft: Identifiable {
    var id: String
    var name: String
}

private struct FranchiseApplySheet: View {
    @Environment(GameStore.self) var store
    var draft: FranchiseApplyDraft
    var onClose: () -> Void

    var body: some View {
        SignPopup(title: "Application to \(draft.name)", to: draft.name,
                  note: "You apply to run a unit under this brand. The brand reviews you, then meets you to agree the terms.",
                  fee: "None to apply", wait: "in about a week or three", button: "Sign and apply",
                  onSend: {
            switch store.act({ $0.applyToFranchiseBrand(draft.id) }) {
            case .ok?: store.show("Application sent. Expect an answer in a week or three.", tone: "good")
            case .closed(let why)?: MBHaptics.play(.refuse); store.show(why, tone: "warn")
            default: break
            }
        }, onClose: onClose)
        .environment(\.outsidePalette, OutsidePalette.game)
    }
}

struct FranchisesView: View {
    @Environment(GameStore.self) var store
    @State private var signing: FranchiseApplyDraft?

    var body: some View {
        MBScroll {
            if let e = store.engine,
               let shelf = store.memo("summary.franchiseShelf", { (g: GameEngine) -> FranchiseShelfSummary in FranchiseShelfSummary.make(g) }) {
                if shelf.lines.isEmpty {
                    MBEmptyState(drawing: .glyph(.emptyFranchise), title: "No brand takes franchisees right now. New brands open their doors each season.")
                        .frame(maxWidth: .infinity, minHeight: 360)
                        .padding(.top, MB.Space.xxl)
                        .accessibilityIdentifier("empty-franchise")
                } else {
                    hero(shelf, e.homeCurrency)
                }
                PlayerFranchiseShelf()
                ForEach(shelf.groups) { (g: FranchiseShelfSummary.Group) in
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        HStack {
                            Text(g.name).mbText(.cardTitle, color: MB.ink)
                            Spacer()
                            Text("\(g.lines.count)").mbText(.caption, color: MB.inkSoft)
                        }
                        LazyVStack(spacing: MB.Space.s) {
                            ForEach(g.lines) { (l: FranchiseShelfSummary.Line) in
                                FranchiseBrandRow(line: l) { (b: FranchiseBrands.Brand) in signing = FranchiseApplyDraft(id: b.id, name: b.name) }
                            }
                        }
                    }
                }
            }
        }
        .mbSheet(item: $signing) { (d: FranchiseApplyDraft) in
            FranchiseApplySheet(draft: d) { signing = nil }
        }
        .mbScreen(title: "Apply to franchises", showsBack: true)
    }

    private func hero(_ shelf: FranchiseShelfSummary, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBHeroFigure(label: "Entry from", amount: shelf.cheapest, currency: cur)
            Text("\(shelf.lines.count) \(shelf.lines.count == 1 ? "brand" : "brands") in \(shelf.groups.count) \(shelf.groups.count == 1 ? "trade" : "trades") take franchisees. Apply, meet them to agree the terms, then start under the brand.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}

struct FranchiseBrandShelf: View {
    @Environment(GameStore.self) var store
    var brands: [FranchiseBrands.Brand]
    @State private var signing: FranchiseApplyDraft?

    var body: some View {
        let ids: Set<String> = Set(brands.map { $0.id })
        let lines: [FranchiseShelfSummary.Line] = (store.memo("summary.franchiseShelf", { (g: GameEngine) -> FranchiseShelfSummary in FranchiseShelfSummary.make(g) })?.lines ?? [])
            .filter { ids.contains($0.id) }
        LazyVStack(spacing: MB.Space.s) {
            ForEach(lines) { (l: FranchiseShelfSummary.Line) in
                FranchiseBrandRow(line: l) { (b: FranchiseBrands.Brand) in signing = FranchiseApplyDraft(id: b.id, name: b.name) }
            }
        }
        .mbSheet(item: $signing) { (d: FranchiseApplyDraft) in
            FranchiseApplySheet(draft: d) { signing = nil }
        }
    }
}

struct FranchiseStepsList: View {
    var steps: [FranchiseBrands.Step]
    @State private var filled = 0
    @State private var pulse = false
    @Environment(\.mbMotion) private var motion

    private var doneCount: Int { steps.filter { $0.state == .done }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { (i: Int, st: FranchiseBrands.Step) in
                HStack(alignment: .top, spacing: MB.Space.m) {
                    track(i, st)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(st.title).mbText(.name, color: st.state == .todo ? MB.inkSoft : MB.ink)
                        Text(st.detail.tidyMoney).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.bottom, i == steps.count - 1 ? 0 : MB.Space.m)
                    Spacer(minLength: 0)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("franchise-steps")
        .onAppear {
            filled = doneCount
            if !motion.reduceMotion { withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { pulse = true } }
        }
        .onChange(of: doneCount) { _, now in
            withAnimation(MBMotion.gauge) { filled = now }
            Task {
                try? await Task.sleep(for: .seconds(0.6))
                MBHaptics.play(.stamp)
            }
        }
    }

    private func track(_ i: Int, _ st: FranchiseBrands.Step) -> some View {
        ZStack(alignment: .top) {
            if i < steps.count - 1 {
                Rectangle().fill(MB.hair).frame(width: 2).padding(.top, 12).frame(maxHeight: .infinity)
                Rectangle().fill(MB.brassHi).frame(width: 2).padding(.top, 12).frame(maxHeight: .infinity)
                    .scaleEffect(y: i < filled ? 1 : 0, anchor: .top)
            }
            node(st.state)
        }
        .frame(width: 14)
    }

    @ViewBuilder private func node(_ s: FranchiseBrands.StepState) -> some View {
        switch s {
        case .done:
            Circle().fill(MB.brassHi).frame(width: 10, height: 10)
                .overlay { MBIconView(.check, size: 8, color: MB.brassInk) }
                .padding(.top, 2)
        case .current, .waiting:
            Circle().stroke(MB.brassHi, lineWidth: 2).frame(width: 12, height: 12)
                .background(Circle().fill(MB.ground))
                .opacity(pulse ? 0.45 : 1)
                .padding(.top, 1)
        case .blocked:
            MBIconView(.close, size: 12, color: MB.loss).background(Circle().fill(MB.ground))
        case .todo:
            Circle().fill(MB.ground).overlay { Circle().stroke(MB.inkFaint, lineWidth: 1.5) }.frame(width: 10, height: 10).padding(.top, 2)
        }
    }
}

struct FranchiseBrandRow: View {
    var line: FranchiseShelfSummary.Line
    var onApply: (FranchiseBrands.Brand) -> Void

    var body: some View {
        let b = line.brand
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                MBCrestWell(art: EmpireArt.trade(b.tradeID), size: .s44, label: b.name)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(b.name).mbText(.name, color: MB.ink).lineLimit(2)
                    Text(b.tierDescription).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            HStack(alignment: .top, spacing: MB.Space.m) {
                FranchiseHalfTile(label: "Entry", value: line.entryText)
                FranchiseHalfTile(label: "Royalty", value: line.royaltyText)
                FranchiseHalfTile(label: "Units", value: "\(b.units)")
            }
            FranchiseStepsList(steps: line.steps)
            next(b)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }

    private func note(_ text: String, _ tint: Color) -> some View {
        Text(text.tidyMoney).mbText(.caption, color: tint).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func next(_ b: FranchiseBrands.Brand) -> some View {
        switch line.status {
        case "pending":
            note("Application sent. Answer in about \(line.answerWeeks.weeksText).", MB.caution)
        case "invited":
            note("They want to talk. Open for \(line.openWeeks) more weeks.", MB.gain)
            NavigationLink { BrandMeetingView(brandID: b.id) } label: { Text("Meet the brand") }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
        case "agreed":
            note(line.agreedText, MB.gain)
            HStack(spacing: MB.Space.s) {
                NavigationLink { BrandMeetingView(brandID: b.id) } label: { Text("Talk again") }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                NavigationLink { StartFranchisedView(brandID: b.id) } label: { Text("Start") }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
            }
        default:
            if line.status == "refused" { note("They turned you down for now.", MB.loss) }
            else if !line.open { note(line.why, MB.inkFaint) }
            if line.open {
                Button("Apply") { onApply(b) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .small))
            }
        }
    }
}

struct BrandMeetingSummary: ScreenSummary {
    var brandID: String
    var name: String
    var subtitle: String
    var contact: String
    var blocked: String?
    var standardFee: Double
    var royalty: Double
    var marketing: Double
    var support: Int
    var termYears: Int
    var currencyCode: String
    var hasPremises: Bool
    var hasVehicles: Bool

    static func make(_ e: GameEngine, brandID: String) -> BrandMeetingSummary? {
        guard let b = e.franchiseBrand(brandID) else { return nil }
        let sx = e.franchiseStatus(b)
        let a = e.franchiseApplication(b.id)
        var blocked: String?
        if !sx.ok { blocked = sx.why.tidyMoney }
        else if !["invited", "agreed"].contains(a["st"].string) { blocked = "Apply first. They will invite you when they have looked at your application." }
        let bd = e.data.catalog[b.tradeID]
        return BrandMeetingSummary(brandID: brandID, name: b.name, subtitle: "\(b.tierDescription) · \(FranchiseBrands.brandWord(b.strength))", contact: b.contact,
                                   blocked: blocked, standardFee: e.franchiseEntryFee(b), royalty: b.royalty, marketing: b.marketingFund, support: b.support,
                                   termYears: b.termYears, currencyCode: e.homeCurrency.country.currencyCode, hasPremises: (bd?.premisesM2 ?? 0) > 0,
                                   hasVehicles: bd?.equipment.contains(where: { $0.vehicleModels != nil }) ?? false)
    }
}

private enum BrandTerm: String, CaseIterable {
    case fee, royalty, cover, rent, vehicles

    var name: String {
        switch self {
        case .fee: return "Entry fee"
        case .royalty: return "Royalty"
        case .cover: return "Fit-out covered"
        case .rent: return "Rent covered"
        case .vehicles: return "Vehicles"
        }
    }

    var values: [Double] {
        switch self {
        case .fee: return [-0.3, -0.2, -0.1, 0, 0.05, 0.1, 0.15, 0.2, 0.25, 0.3]
        case .royalty: return [-0.03, -0.02, -0.01, 0, 0.005, 0.01, 0.015, 0.02, 0.025, 0.03]
        case .cover, .rent: return [0, 1, 2]
        case .vehicles: return [0, 1]
        }
    }

    var upTitle: String {
        switch self {
        case .fee: return "Lower the entry fee"
        case .royalty: return "Lower the royalty"
        case .cover: return "Cover more of the fit-out"
        case .rent: return "Cover more of the rent"
        case .vehicles: return "They cover half the vehicles"
        }
    }

    var downTitle: String {
        switch self {
        case .fee: return "Raise the entry fee"
        case .royalty: return "Raise the royalty"
        case .cover: return "Cover less of the fit-out"
        case .rent: return "Cover less of the rent"
        case .vehicles: return "You buy the vehicles"
        }
    }

    func value(_ a: FranchiseBrands.Ask) -> Double {
        switch self {
        case .fee: return a.fee
        case .royalty: return a.royalty
        case .cover: return Double(a.cover)
        case .rent: return Double(a.rent)
        case .vehicles: return Double(a.vehicles)
        }
    }

    func apply(_ a: inout FranchiseBrands.Ask, _ v: Double) {
        switch self {
        case .fee: a.fee = v
        case .royalty: a.royalty = v
        case .cover: a.cover = Int(v)
        case .rent: a.rent = Int(v)
        case .vehicles: a.vehicles = Int(v)
        }
    }

    func index(_ a: FranchiseBrands.Ask) -> Int {
        let current: Double = value(a)
        return values.firstIndex(where: { abs($0 - current) < 0.0001 }) ?? 0
    }

    func label(_ v: Double, royalty: Double) -> String {
        switch self {
        case .fee: return v < 0 ? "Pay \(Int(saturating: -v * 100))% more" : v > 0 ? "\(Int(saturating: v * 100))% off" : "Standard"
        case .royalty: return Currency.percent(max(0, royalty - v), decimals: 1) + (v == 0 ? " (standard)" : "")
        case .cover: return ["None", "40%", "70%"][min(2, max(0, Int(v)))]
        case .rent: return ["None", "6 months", "12 months"][min(2, max(0, Int(v)))]
        case .vehicles: return v == 0 ? "You buy" : "They cover half"
        }
    }
}

@MainActor
private final class BrandMeetingSession {
    let summary: BrandMeetingSummary
    var ask = FranchiseBrands.Ask()
    var terms: FranchiseBrands.Terms?
    var outcome: (text: String, tone: String)?
    private var counter = 0

    init(_ s: BrandMeetingSummary) { summary = s }

    var party: MBTalkParty { MBTalkParty(name: summary.contact, role: summary.name) }

    private func nextID() -> String {
        counter += 1
        return "brand.\(summary.brandID).\(counter)"
    }

    private func line(_ text: String) -> MBChatMessage { MBChatMessage(id: nextID(), kind: .theirs, sender: party, text: text) }

    private func coverText(_ c: Int) -> String { ["None", "About 40%", "About 70%"][min(2, max(0, c))] }

    private func offer(fee: Double, royalty: Double, marketing: Double, cover: Int, rent: Int, vehicles: Int, decision: MBChatOffer.Decision?) -> MBChatMessage {
        var details: [MBChatOffer.Detail] = [
            MBChatOffer.Detail(label: "Royalty", value: Currency.percent(royalty, decimals: 1)),
            MBChatOffer.Detail(label: "Marketing fund", value: Currency.percent(marketing, decimals: 0)),
            MBChatOffer.Detail(label: "Fit-out covered", value: coverText(cover)),
        ]
        if summary.hasPremises { details.append(MBChatOffer.Detail(label: "Rent covered", value: ["None", "6 months", "12 months"][min(2, max(0, rent))])) }
        if summary.hasVehicles { details.append(MBChatOffer.Detail(label: "Vehicles", value: vehicles == 0 ? "You buy" : "They cover half")) }
        return MBChatMessage(id: nextID(), kind: .offer, sender: nil,
                             offer: MBChatOffer(kindLine: "Terms on the table", amount: fee, details: details, decision: decision))
    }

    private func standardOffer() -> MBChatMessage {
        offer(fee: summary.standardFee, royalty: summary.royalty, marketing: summary.marketing, cover: summary.support, rent: 0, vehicles: 0, decision: nil)
    }

    private func termsOffer(_ t: FranchiseBrands.Terms, _ decision: MBChatOffer.Decision?) -> MBChatMessage {
        offer(fee: t.fee, royalty: t.royalty, marketing: t.marketing, cover: t.cover, rent: t.rent, vehicles: t.vehicles, decision: decision)
    }

    private var available: [BrandTerm] {
        BrandTerm.allCases.filter { ($0 != .rent || summary.hasPremises) && ($0 != .vehicles || summary.hasVehicles) }
    }

    func menu() -> [MBChatOption] {
        var list: [MBChatOption] = available.map { (t: BrandTerm) -> MBChatOption in
            MBChatOption(id: "term.\(t.rawValue)", title: t.name, consequence: t.label(t.values[t.index(ask)], royalty: summary.royalty), role: .neutral)
        }
        list.append(MBChatOption(id: "propose", title: "Propose these terms", role: .positive))
        if terms != nil {
            list.append(MBChatOption(id: "sign", title: "Sign this deal", role: .positive, holds: true))
        }
        return list
    }

    private func steps(_ term: BrandTerm) -> [MBChatOption] {
        let i: Int = term.index(ask)
        let values: [Double] = term.values
        let canUp: Bool = i < values.count - 1
        let canDown: Bool = i > 0
        return [
            MBChatOption(id: "set.\(term.rawValue).\(i + 1)", title: term.upTitle, consequence: canUp ? term.label(values[i + 1], royalty: summary.royalty) : "",
                         role: .neutral, blockedReason: canUp ? nil : "That is as far as they go."),
            MBChatOption(id: "set.\(term.rawValue).\(i - 1)", title: term.downTitle, consequence: canDown ? term.label(values[i - 1], royalty: summary.royalty) : "",
                         role: .neutral, blockedReason: canDown ? nil : "That is the standard end of the range."),
            MBChatOption(id: "keep", title: "Keep \(term.label(values[i], royalty: summary.royalty))", role: .neutral),
        ]
    }

    func start() -> MBTalk {
        var talk: MBTalk = MBTalkRouter.brandMeeting(summary)
        talk.messages.append(standardOffer())
        talk.options = menu()
        return talk
    }

    func answer(_ o: MBChatOption, store: GameStore) -> MBTalkStep? {
        if o.id == "keep" { return MBTalkStep(messages: [], options: menu(), status: .needsAnswer) }
        if o.id.hasPrefix("term."), let term = BrandTerm(rawValue: String(o.id.dropFirst(5))) {
            return MBTalkStep(messages: [], options: steps(term), status: .needsAnswer)
        }
        if o.id.hasPrefix("set.") {
            let parts: [Substring] = o.id.split(separator: ".")
            guard parts.count == 3, let term = BrandTerm(rawValue: String(parts[1])), let index = Int(parts[2]), term.values.indices.contains(index) else { return nil }
            term.apply(&ask, term.values[index])
            terms = nil
            return MBTalkStep(messages: [], options: steps(term), status: .needsAnswer)
        }
        if o.id == "propose" { return propose(store) }
        if o.id == "sign" { return sign(store) }
        return nil
    }

    private func propose(_ store: GameStore) -> MBTalkStep? {
        let id = summary.brandID
        let current = ask
        guard let r = store.act({ $0.negotiateFranchise(id, ask: current) }) ?? nil else { return nil }
        if let c = r.counter { ask = c }
        let signable: Bool = r.terms != nil && (r.kind == .accept || r.kind == .counter)
        terms = signable ? r.terms : nil
        var messages: [MBChatMessage] = [line(r.message)]
        if let t = r.terms { messages.append(termsOffer(t, r.kind == .counter ? .countered : nil)) }
        return MBTalkStep(messages: messages, options: menu(), status: .needsAnswer)
    }

    private func sign(_ store: GameStore) -> MBTalkStep? {
        guard let t = terms else { return nil }
        let id = summary.brandID
        store.act { $0.signFranchiseTerms(id, terms: t) }
        if store.engine?.franchiseAgreedTerms(id) != nil {
            outcome = ("Terms agreed. Start the company under the brand from the list.", "good")
            return MBTalkStep(messages: [line("Then we have a deal."), termsOffer(t, .signed)], options: [], status: .resolved)
        }
        terms = nil
        MBHaptics.play(.refuse)
        return MBTalkStep(messages: [line("We did not sign. Talk to me again.")], options: menu(), status: .needsAnswer)
    }
}

extension MBTalkRouter {
    static func brandMeeting(_ s: BrandMeetingSummary) -> MBTalk {
        let party = MBTalkParty(name: s.contact, role: s.name)
        let opening = MBChatMessage(id: "brand.\(s.brandID).0", kind: .theirs, sender: party,
                                    text: "\(s.contact) is listening. Standard terms are below. Ask for what would make this work for you.")
        return MBTalk(id: "brand.\(s.brandID)", kind: .franchise, party: party, title: s.name, status: .needsAnswer, messages: [opening])
    }
}

struct BrandMeetingView: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var brandID: String
    @State private var session: BrandMeetingSession?
    @State private var talk: MBTalk?
    @State private var summary: BrandMeetingSummary?
    @State private var loaded = false

    var body: some View {
        Group {
            if let session, let talk, summary?.blocked == nil {
                MBChatScreen(talk: talk, onAnswer: { (o: MBChatOption) -> MBTalkStep? in session.answer(o, store: store) }, onSend: nil, onBack: { leave(session) })
            } else if let summary, let why = summary.blocked {
                MBEmptyState(drawing: .nothingYet, title: why).mbScreen(title: summary.name, subtitle: summary.subtitle, showsBack: true)
            } else if loaded {
                MBEmptyState(drawing: .nothingFound, title: "This brand is not taking franchisees now.").mbScreen(title: "Franchise brand", showsBack: true)
            } else {
                Color.clear
            }
        }
        .onAppear { load() }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let s = store.memo("summary.brandMeeting.\(brandID)", { (g: GameEngine) -> BrandMeetingSummary? in BrandMeetingSummary.make(g, brandID: brandID) }) ?? nil else { return }
        summary = s
        let made = BrandMeetingSession(s)
        session = made
        talk = made.start()
    }

    private func leave(_ session: BrandMeetingSession) {
        dismiss()
        if let o = session.outcome { store.show(o.text, tone: o.tone) }
    }
}

struct StartFranchisedView: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var brandID: String
    @State private var cityID = ""
    @State private var name = ""
    @State private var rentIndex: Int?
    @State private var buying = false
    @State private var meeting = false

    private struct StartFigures {
        var total: Double
        var fund: Double
        var short: Double
        var left: Double
        var available: Double
    }

    var body: some View {
        Group {
            if let e = store.engine, let b = e.franchiseBrand(brandID), let t = e.franchiseAgreedTerms(brandID) {
                let cc: String = e.franchiseApplication(brandID)["country"].string
                let country = e.data.countries.resolve(cc.isEmpty ? e.state.homeCountryCode : cc, orHome: e.state.homeCountryCode)
                let cur = Currency(country: country, rates: ExchangeRates(drift: e.state.exchangeRates.values))
                let appCity: String = e.franchiseApplication(brandID)["city"].string
                let city: String = cityID.isEmpty ? (appCity.isEmpty ? (country.cities.first?.id ?? "") : appCity) : cityID
                content(e, b, t, country, cur, city)
                    .mbScreen(title: "Start under \(b.name)", showsBack: true)
            } else {
                MBEmptyState(drawing: .nothingYet, title: "These terms have expired.", actionTitle: "Meet the brand again", action: { meeting = true })
                    .mbScreen(title: "Start under the brand", showsBack: true)
            }
        }
        .navigationDestination(isPresented: $meeting) { BrandMeetingView(brandID: brandID) }
    }

    @ViewBuilder private func content(_ e: GameEngine, _ b: FranchiseBrands.Brand, _ t: FranchiseBrands.Terms, _ country: Country, _ cur: Currency, _ city: String) -> some View {
        if city.isEmpty {
            MBEmptyState(drawing: .error, title: "This country has no city to open in.", action: nil)
        } else {
            let pick = rentIndex.map { NewCompanyPlan.Pick(listingIndex: $0, buy: buying) }
            let fp = e.franchiseStartPlan(brandID: brandID, cityID: city, pick: pick)
            MBScroll {
                whereAndHow(country, city: city)
                if let fp {
                    plan(e, b, t, fp, cur: cur, city: city, pick: pick)
                } else {
                    MBEmptyState(drawing: .nothingFound, title: "These premises cannot be priced now. Choose another city.", action: nil)
                }
            }
        }
    }

    private func whereAndHow(_ country: Country, city: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Where and how").mbText(.cardTitle, color: MB.ink)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: MB.Space.s) {
                    ForEach(country.cities) { (c: City) in
                        MBChip(title: c.name, isSelected: c.id == city) {
                            cityID = c.id
                            rentIndex = nil
                        }
                    }
                }
            }
            TextField("Company name", text: $name)
                .textFieldStyle(.plain)
                .mbText(.body, color: MB.ink)
                .padding(MB.Space.m)
                .mbWell()
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func figures(_ e: GameEngine, _ fp: (plan: NewCompanyPlan, fee: Double)) -> StartFigures {
        let outlay: Double = fp.plan.estimate.personalOutlay
        let total: Double = fp.plan.total + fp.fee
        let liquid: Double = Payments.liquid(e.state)
        let fund: Double = max(0, min(total * 1.15, liquid - outlay))
        return StartFigures(total: total, fund: fund, short: max(0, total + outlay - liquid), left: max(0, liquid - outlay - fund), available: liquid)
    }

    @ViewBuilder private func plan(_ e: GameEngine, _ b: FranchiseBrands.Brand, _ t: FranchiseBrands.Terms, _ fp: (plan: NewCompanyPlan, fee: Double),
                                   cur: Currency, city: String, pick: NewCompanyPlan.Pick?) -> some View {
        let f: StartFigures = figures(e, fp)
        PremisesPicker(plan: fp.plan, cur: cur, rentIndex: $rentIndex, buying: $buying)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBHeroFigure(label: "Total to find", amount: f.total, currency: cur)
            Text("Estimate plus entry fee, before the brand's cover.").mbText(.caption, color: MB.inkSoft)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        costs(t, fp, f, cur)
        risks(b, t, f, cur)
        MBHoldButton(title: "Hold to start", doneTitle: "Started", tone: .gold) { start(b, t, f, fp, cur, city: city, pick: pick) }
    }

    private func costs(_ t: FranchiseBrands.Terms, _ fp: (plan: NewCompanyPlan, fee: Double), _ f: StartFigures, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Start-up cost").mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.xs)
            MBRow(title: "Start-up estimate", subtitle: "Documents, equipment, the place you picked, stock, first payroll.") { Text(cur.tidyShort(fp.plan.total)).mbText(.rowFigure, color: MB.ink) }
            MBRow(title: "Franchise entry fee") { Text(cur.tidyShort(fp.fee)).mbText(.rowFigure, color: MB.ink) }
            if t.cover > 0 || t.rent > 0 || t.vehicles != 0 {
                MBRow(title: "The brand covers", subtitle: "It arrives in your account when you start.") { Text("Part of the set-up").mbText(.rowFigure, color: MB.gain) }
            }
            MBRow(title: "You have") { Text(cur.tidyShort(f.available)).mbText(.rowFigure, color: MB.ink) }
            MBRow(title: "Left afterwards") { Text(cur.tidyShort(f.left)).mbText(.rowFigure, color: f.left > 0 ? MB.gain : MB.caution) }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func risk(_ text: String, _ tint: Color) -> some View {
        MBRow(title: text, leading: { Circle().fill(tint).frame(width: 8, height: 8) })
    }

    private func risks(_ b: FranchiseBrands.Brand, _ t: FranchiseBrands.Terms, _ f: StartFigures, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Risks").mbText(.cardTitle, color: MB.ink).padding(.bottom, MB.Space.xs)
            risk("You pay \(Currency.percent(t.royalty, decimals: 1)) of sales as royalty and \(Currency.percent(t.marketing, decimals: 0)) to the brand's marketing for \(b.termYears) years. Leaving early means a buyout.", MB.caution)
            risk("The brand sets standards you must keep. The brand approves the place you pick; the equipment is set up with the standard choices.", MB.caution)
            if f.short > 0 {
                risk("You are \(cur.tidyShort(f.short)) short. If the company cannot pay the entry fee it starts independent, without the brand.", MB.loss)
            }
            risk("It earns nothing until it is set up and open.", MB.caution)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func start(_ b: FranchiseBrands.Brand, _ t: FranchiseBrands.Terms, _ f: StartFigures, _ fp: (plan: NewCompanyPlan, fee: Double), _ cur: Currency,
                       city: String, pick: NewCompanyPlan.Pick?) {
        let r = store.act { $0.startFranchisedCompanyChoosingPremises(brandID: brandID, cityID: city, name: name, pick: pick) }
        switch r {
        case .success(let out)?:
            if out.premises == .notEnoughCash {
                store.show("The company could not pay for the place you picked. Choose premises in AirStay.", tone: "warn")
            }
            store.post(MBEvent(level: .moment, family: .dealSigned, title: name.isEmpty ? "Started under \(b.name)" : name, text: "Started under \(b.name).",
                               amount: f.total, currencyCode: cur.country.currencyCode, companyID: out.companyID, crest: store.engine.map { EmpireArt.company(out.companyID, in: $0) },
                               layout: .contract, seal: "Founded", painting: nil, feel: .sealThud, sound: .stamp, link: .company(out.companyID)))
            dismiss()
        case .failure(.banned(let why))?:
            MBHaptics.play(.refuse)
            store.show(why, tone: "bad")
        case .failure(.notEnoughCash)?:
            MBHaptics.play(.refuse)
            store.show("Not enough cash for the registration costs.", tone: "warn")
        default:
            MBHaptics.play(.refuse)
            store.show("Not possible here.", tone: "warn")
        }
    }
}
