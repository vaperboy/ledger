import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Simulation

struct FoundCompanyScreen: View {
    enum Step: Int { case trade, setup, sign }

    @Environment(GameStore.self) var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var step: Step = .trade
    @State private var draft = NewCompanyDraft(tradeID: "", cityID: "", name: "", pick: nil)
    @State private var estimator = StartEstimator()
    @State private var summary: FoundCompanySummary?
    @State private var query = ""
    @State private var fitsCash = false
    @State private var fastPayback = false
    @State private var handsOffOnly = false
    @State private var skillOnly = false
    @State private var sector = "All"
    @State private var showCities = false
    @State private var refusal: String?
    @State private var founding = false

    private var key: String {
        "\(draft.tradeID)|\(draft.cityID)|\(String(describing: draft.pick))|\(draft.choices)|\(Int(summary?.cash ?? 0))|\(estimator.done.count / 4)"
    }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            if !typeSize.isAccessibilitySize {
                preview.padding(.horizontal, MB.Space.page)
            }
            Group {
                switch step {
                case .trade: tradeStep
                case .setup: setupStep
                case .sign: signStep
                }
            }
            .id(step)
            .transition(.opacity.combined(with: .offset(x: 12)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .mbScreen(title: "Found a company", subtitle: "Step \(step.rawValue + 1) of 3", showsBack: step == .trade)
        .mbSheet(isPresented: $showCities, title: "City", detent: .fit) { cityList }
        .task(id: draft.cityID) {
            guard let e = store.engine else { return }
            if draft.cityID.isEmpty { draft.cityID = e.state.player.cityID; return }
            estimator.warm(e, cityID: draft.cityID)
        }
        .task(id: key) { await rebuild() }
        .onDisappear { estimator.cancelWarm() }
    }

    private func rebuild() async {
        guard let e = store.engine, !draft.cityID.isEmpty else { return }
        let d: NewCompanyDraft = draft
        let done: [String: StartEstimate] = estimator.done
        let built = await Task.detached(priority: .userInitiated) { FoundCompanySummary.make(e, draft: d, estimates: done) }.value
        if built != summary { summary = built }
    }

    private var preview: some View {
        FoundingPreview(draft: draft, summary: summary, trade: summary?.trades.first { $0.id == draft.tradeID })
    }

    @ViewBuilder private var scrolledPreview: some View {
        if typeSize.isAccessibilitySize { preview }
    }

    private var currency: Currency? { summary?.currency ?? store.engine?.homeCurrency }

    private func go(_ next: Step) {
        MBHaptics.play(.pressMain)
        MBSound.play(.tapMain)
        withAnimation(MBMotion.enter) { step = next }
    }

    private func back() {
        withAnimation(MBMotion.enter) { step = Step(rawValue: step.rawValue - 1) ?? .trade }
    }

    private var filtering: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty || fitsCash || fastPayback || handsOffOnly || skillOnly || sector != "All"
    }

    private func clearFilters() {
        query = ""
        fitsCash = false
        fastPayback = false
        handsOffOnly = false
        skillOnly = false
        sector = "All"
    }

    private func shown(_ s: FoundCompanySummary) -> [TradeChoice] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let known: [Int] = s.trades.filter { $0.choosable }.compactMap { $0.paybackHigh }.sorted()
        let cut: Int = known.isEmpty ? 0 : known[(known.count - 1) / 3]
        return s.trades.filter { t in
            if !q.isEmpty && !(t.name.lowercased().contains(q) || t.sector.lowercased().contains(q)) { return false }
            if sector != "All" && t.sector != sector { return false }
            if fitsCash && !t.choosable { return false }
            if handsOffOnly && !t.handsOff { return false }
            if skillOnly && !t.needsSkill { return false }
            if fastPayback { guard let h = t.paybackHigh, h <= cut else { return false } }
            return true
        }
    }

    private func select(_ t: TradeChoice) {
        if t.choosable {
            draft.tradeID = t.id
            draft.pick = nil
            draft.choices = SetupChoices()
            MBHaptics.play(.select)
            MBSound.play(.select)
        } else {
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
            if let r = t.reason { store.tell("", r, tone: "warn") }
        }
    }

    private func pickCity(_ id: String) {
        draft.cityID = id
        draft.tradeID = ""
        draft.pick = nil
        showCities = false
    }

    private var cityList: some View {
        VStack(spacing: 0) {
            ForEach(summary?.cities ?? []) { c in
                Button { pickCity(c.id) } label: {
                    MBRow(title: c.name) {
                        if c.id == draft.cityID { Text("Chosen").mbText(.caption, color: MB.brass) }
                    }
                }
                .buttonStyle(MBRowButtonStyle())
            }
        }
    }

    private func cityChip(_ title: String) -> some View {
        MBChip(title: title) { showCities = true }
            .accessibilityIdentifier("found-city")
    }

    private var tradeColumns: [GridItem] { [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)] }

    private var tradeStep: some View {
        MBScroll {
            scrolledPreview
            MBField(text: $query, placeholder: "Search trades")
                .accessibilityIdentifier("start-search")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: MB.Space.s) {
                    MBChip(title: "Fits my cash", isSelected: fitsCash) { fitsCash.toggle() }
                    MBChip(title: "Fast payback", isSelected: fastPayback) { fastPayback.toggle() }
                    MBChip(title: "Hands-off", isSelected: handsOffOnly) { handsOffOnly.toggle() }
                    MBChip(title: "Skill", isSelected: skillOnly) { skillOnly.toggle() }
                    cityChip("Priced for \(summary?.cityName ?? "your city")")
                }
            }
            if let s = summary {
                MBSegmented(selection: $sector, items: ["All"] + s.sectors, title: { $0 }, style: .tabs, label: "Sector")
                tradeList(s)
            } else {
                LazyVGrid(columns: tradeColumns, spacing: MB.Space.gutter) {
                    ForEach(0..<6, id: \.self) { _ in MBSkeletonCard(kind: .half) }
                }
            }
            Text("Nothing is guaranteed: a new business can lose money at first.")
                .mbText(.caption, color: MB.inkFaint)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func tradeList(_ s: FoundCompanySummary) -> some View {
        let list: [TradeChoice] = shown(s)
        if list.isEmpty {
            MBEmptyState.nothingFound(title: "No trade matches.", actionTitle: "Clear filters", action: { clearFilters() })
        } else {
            if !s.suggested.isEmpty && !filtering {
                Text("Suggested for your cash").mbText(.cardTitle, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
                LazyVGrid(columns: tradeColumns, spacing: MB.Space.gutter) {
                    ForEach(s.suggested.compactMap { id in s.trades.first { $0.id == id } }) { t in tradeCard(t, s) }
                }
                Text("Every trade").mbText(.cardTitle, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
            }
            LazyVGrid(columns: tradeColumns, spacing: MB.Space.gutter) {
                ForEach(list) { t in tradeCard(t, s) }
            }
        }
    }

    private func tradeCard(_ t: TradeChoice, _ s: FoundCompanySummary) -> some View {
        TradeChoiceCard(choice: t, selected: t.id == draft.tradeID, currency: s.currency) { select(t) }
            .equatable()
            .animation(MBMotion.fade, value: t.payback)
    }

    private func stockTitle(_ s: SetupChoices.Stock) -> String { s == .full ? "Full stock" : s == .half ? "Half" : "None" }

    private func makePick(_ plan: NewCompanyPlan, index: Int?, buy: Bool) -> NewCompanyPlan.Pick? {
        guard plan.premisesKind == .place else { return nil }
        let buying: Bool = buy && (plan.options.first { $0.index == (index ?? plan.standardIndex) }?.canBuy ?? false)
        if index == nil && !buying { return nil }
        return NewCompanyPlan.Pick(listingIndex: index ?? plan.standardIndex, buy: buying)
    }

    private func rentBinding(_ plan: NewCompanyPlan) -> Binding<Int?> {
        Binding(get: { draft.pick?.listingIndex }, set: { draft.pick = makePick(plan, index: $0, buy: draft.pick?.buy ?? false) })
    }

    private func buyBinding(_ plan: NewCompanyPlan) -> Binding<Bool> {
        Binding(get: { draft.pick?.buy ?? false }, set: { draft.pick = makePick(plan, index: draft.pick?.listingIndex, buy: $0) })
    }

    private func apply(_ a: PlanAlternative) {
        if a.id == "lean" {
            draft.choices.optionalEquipment = false
            draft.choices.team = .minimum
            draft.choices.stock = draft.choices.stock == .full ? .half : .none
            draft.choices.putInto = nil
        } else if a.id == "rent", let p = draft.pick {
            draft.pick = NewCompanyPlan.Pick(listingIndex: p.listingIndex, buy: false)
        }
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
    }

    @ViewBuilder private func money(_ v: Double, _ role: MBTextRole = .rowFigure, _ kind: MBMoneyKind = .cost) -> some View {
        if let currency { MBMoney(amount: v, currency: currency, role: role, kind: kind) }
    }

    private func short(_ v: Double) -> String { currency?.display(v) ?? "" }

    @ViewBuilder private func group(_ plan: NewCompanyPlan, _ title: String, _ kinds: [PlanLine.Kind]) -> some View {
        let rows: [PlanLine] = plan.lines.filter { kinds.contains($0.kind) }
        if !rows.isEmpty {
            MBRow(title: title) { money(rows.reduce(0) { $0 + $1.amount }) }
            ForEach(rows) { l in
                Text(l.title + " · " + short(l.amount) + (l.note.isEmpty ? "" : " · " + l.note)).mbText(.caption, color: MB.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder private var setupStep: some View {
        if let s = summary, let plan = s.plan, let t = store.engine?.data.catalog[draft.tradeID] {
            MBScroll {
                scrolledPreview
                card {
                    Text("Name").mbText(.cardTitle, color: MB.ink)
                    MBField(text: $draft.name, placeholder: t.name).accessibilityIdentifier("new-company-name")
                    Text("Leave it empty and one is chosen for you.").mbText(.caption, color: MB.inkFaint)
                    cityChip("City: \(s.cityName)")
                }
                SalesChannelPicker(tradeID: draft.tradeID, channel: Binding(get: { draft.choices.channel ?? .consumers }, set: { draft.choices.channel = $0 }))
                PremisesPicker(plan: plan, cur: s.currency, rentIndex: rentBinding(plan), buying: buyBinding(plan))
                moneyCard(s, plan)
                yourMoneyCard(plan)
                if let m = s.monthly { monthlyCard(m) }
                if s.brands > 0 {
                    NavigationLink { FranchisesView() } label: {
                        MBRow(title: "Under a franchise brand instead", subtitle: "\(s.brands) \(s.brands == 1 ? "brand looks" : "brands look") for operators in this trade", chevron: true)
                    }
                    .buttonStyle(MBRowButtonStyle())
                }
            }
        } else {
            MBScroll {
                scrolledPreview
                MBSkeletonCard(kind: .wide)
            }
        }
    }

    private func moneyCard(_ s: FoundCompanySummary, _ plan: NewCompanyPlan) -> some View {
        card {
            Text("What it costs").mbText(.cardTitle, color: MB.ink)
            group(plan, "Must be paid", [.mandatory])
            group(plan, "Deposits (come back when you leave)", [.deposit])
            group(plan, "Fees", [.fee])
            group(plan, "Optional, chosen by you", [.optional])
            group(plan, "Working capital (keep it in your account)", [.workingCapital])
            MBRow(title: "Needed now", subtitle: "Recommended investment: \(short(plan.recommendedInvestment)). Nothing is bought or hired for you.") { money(plan.neededNow, .bigFigure) }
            if plan.estimate.shareCapital > 0 {
                MBRow(title: "Share capital", subtitle: "Registered as your investment; the money stays in your account.") { money(plan.estimate.shareCapital) }
            }
            Text(s.taxNote).mbText(.caption, color: MB.inkFaint)
            if plan.estimate.stock > 0 {
                Text("Opening stock").mbText(.cardTitle, color: MB.ink)
                MBSegmented(selection: Binding(get: { draft.choices.stock }, set: { draft.choices.stock = $0 }), items: SetupChoices.Stock.allCases, title: stockTitle, style: .tabs, label: "Opening stock")
                Text("Opening stock of the standard size costs \(short(plan.estimate.stock)). It is bought when the last paper is approved.").mbText(.caption, color: MB.inkSoft)
            }
        }
    }

    private func yourMoneyCard(_ plan: NewCompanyPlan) -> some View {
        card {
            Text("Your money").mbText(.cardTitle, color: MB.ink)
            MBRow(title: "You have") { money(plan.available, .rowFigure, .amount) }
            MBRow(title: "Registration fees and share capital") { money(plan.registrationAndCapital) }
            MBRow(title: "Set aside for the start", subtitle: draft.choices.putInto == nil ? "Keeps your reserve of \(short(plan.personalReserve))." : "Your own figure.") { money(plan.intoCompany) }
            MBRow(title: "Left in your account", subtitle: (plan.keepsReserve ? "Above" : "Below") + " your reserve of \(short(plan.personalReserve)).") {
                if let currency {
                    MBRollingFigure(value: plan.accountsAfter, currency: currency, role: .rowFigure, kind: .amount, tint: plan.keepsReserve ? MB.gain : MB.caution)
                }
            }
            MBRow(title: "Set-up budget left") { money(plan.companyCashAfterSetup, .rowFigure, .amount) }
            if plan.shortfall > 0 {
                Text("Short by \(short(plan.shortfall)). Set-up pays the mandatory costs first and skips what cash cannot carry (listed after); it opens when the money is there.")
                    .mbText(.caption, color: MB.caution)
            }
            if draft.choices.putInto != nil {
                Button("Go back to the amount that keeps my reserve") { draft.choices.putInto = nil }
                    .buttonStyle(MBQuietButtonStyle())
            } else if plan.shortfall > 0 && plan.available - plan.registrationAndCapital > plan.intoCompany {
                Button("Put in all my money instead (\(short(max(0, plan.available - plan.registrationAndCapital))))") {
                    draft.choices.putInto = max(0, plan.available - plan.registrationAndCapital)
                }
                .buttonStyle(MBQuietButtonStyle())
            }
            if !plan.alternatives.isEmpty {
                Text("Cheaper ways to start").mbText(.cardTitle, color: MB.ink)
                ForEach(plan.alternatives) { a in
                    MBRow(title: a.title, subtitle: a.detail) { MBChip(title: "Use this") { apply(a) } }
                }
            }
        }
    }

    private func monthlyCard(_ m: MonthlyFixedCostEstimate) -> some View {
        card {
            Text("After opening, each month").mbText(.cardTitle, color: MB.ink)
            ForEach(m.lines) { l in
                MBRow(title: l.id == "wages" ? "Wages for \(m.staffCount) \(m.staffCount == 1 ? "person" : "people")" : l.label) { money(l.amount) }
            }
            MBRow(title: "About") { money(m.total, .rowFigure) }
        }
    }

    private func premisesText(_ plan: NewCompanyPlan) -> String {
        switch plan.premisesKind {
        case .none: return "None needed"
        case .home: return "Starts at home"
        case .place:
            let o = plan.options.first { $0.index == (plan.pick?.listingIndex ?? plan.standardIndex) }
            return ((plan.pick?.buy ?? false) ? "Buy: " : "Rent: ") + (o?.name ?? "a place")
        }
    }

    @ViewBuilder private var signStep: some View {
        if let s = summary, let plan = s.plan {
            MBScroll {
                scrolledPreview
                MBHeroFigure(label: "Paid today from your cash", amount: plan.payToday, currency: s.currency)
                    .frame(maxWidth: .infinity, alignment: .leading)
                card {
                    MBRow(title: "Left after") { money(plan.accountsAfter, .rowFigure, .amount) }
                    MBRow(title: "Your reserve") { money(plan.personalReserve, .rowFigure, .amount) }
                    if let monthly = s.monthly { MBRow(title: "Monthly") { Text("about " + short(monthly.total)).mbText(.rowFigure, color: MB.ink) } }
                    MBRow(title: "Premises") { Text(premisesText(plan)).mbText(.body, color: MB.ink) }
                    MBRow(title: "How you sell") { Text((draft.choices.channel ?? .consumers).title).mbText(.body, color: MB.ink) }
                }
                if plan.shortfall > 0 || !plan.risks.isEmpty {
                    card {
                        Text("Risks").mbText(.cardTitle, color: MB.ink)
                        ForEach(Array(plan.risks.enumerated()), id: \.offset) { (_: Int, r: String) in
                            Text(r).mbText(.caption, color: MB.inkSoft)
                        }
                        if plan.shortfall > 0 {
                            Text("Short by \(short(plan.shortfall)): opening waits for money.").mbText(.caption, color: MB.caution)
                        }
                    }
                }
            }
        } else {
            MBScroll {
                scrolledPreview
                MBSkeletonCard(kind: .wide)
            }
        }
    }

    private var blockedReason: String? {
        guard let plan = summary?.plan else { return "This company can no longer be priced." }
        return plan.registrationShortfall > 0 ? "Needs \(short(plan.registrationShortfall)) more cash." : nil
    }

    private var selectedChoice: TradeChoice? {
        summary?.trades.first { $0.id == draft.tradeID && $0.choosable }
    }

    private var bottomBar: some View {
        VStack(spacing: MB.Space.s) {
            if step != .trade, let r = blockedReason {
                Text(r).mbText(.caption, color: MB.caution)
            }
            if step == .sign, let refusal {
                Text(refusal).mbText(.caption, color: MB.loss)
                    .accessibilityIdentifier("register-refusal")
            }
            HStack(spacing: MB.Space.m) {
                if step != .trade {
                    Button("Back") { back() }.buttonStyle(MBQuietButtonStyle())
                }
                primary
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var primary: some View {
        switch step {
        case .trade:
            Button(selectedChoice.map { "Continue · \($0.name)" } ?? "Choose a trade") { go(.setup) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(selectedChoice == nil)
                .accessibilityIdentifier("new-company-start")
        case .setup:
            Button("Review · " + short(summary?.plan?.payToday ?? 0)) { go(.sign) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(blockedReason != nil)
                .accessibilityIdentifier("new-company-review")
        case .sign:
            MBHoldButton(title: "Hold to found", doneTitle: "Founded", tone: .gold, duration: 1.1, identifier: "new-company-pay") { found() }
                .disabled(blockedReason != nil || founding)
        }
    }

    private func found() {
        guard let e = store.engine, let s = summary, let plan = s.plan, !founding else { return }
        founding = true
        refusal = nil
        let cashBefore: Double = s.cash
        let tradeName: String = e.data.catalog[draft.tradeID]?.name ?? ""
        let request = FoundingRequest(tradeID: draft.tradeID, cityID: draft.cityID, size: draft.size(e), name: draft.name.trimmingCharacters(in: .whitespaces), pick: draft.pick, choices: draft.choices)
        switch CompanyFounding.commit(request, store: store) {
        case .founded(let id, let note):
            let state = store.engine?.state
            let name: String = state?.companies.first { $0.id == id }?.name ?? tradeName
            FoundingCenter.shared.begin(FoundingMoment.Summary(
                companyName: name, tradeID: draft.tradeID, tradeName: tradeName, cityName: s.cityName, cost: plan.payToday,
                cashBefore: cashBefore, cashAfter: state.map { Payments.liquid($0) } ?? cashBefore, loan: 0, currency: s.currency,
                dateText: GameCalendar.dateString(week: state?.week ?? 0, dayOffset: state?.day ?? 0), first: false, companyID: id,
                opensLine: "Opens when set-up is done"), events: store.events)
            if let note { store.tell("", note, tone: "warn") }
            Task {
                await MBMotion.sleep(0.25)
                store.popToRoot(store.tab)
            }
        case .refused(let why):
            founding = false
            refusal = why
            MBHaptics.play(.refuse)
            MBSound.play(.refuse)
        }
    }
}

private struct FoundingPreview: View {
    var draft: NewCompanyDraft
    var summary: FoundCompanySummary?
    var trade: TradeChoice?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var shownName: String {
        let typed = draft.name.trimmingCharacters(in: .whitespaces)
        return typed.isEmpty ? (trade?.name ?? "Your next company") : typed
    }

    var body: some View {
        let large = typeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s)) : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.s))
        VStack(alignment: .leading, spacing: 0) {
            band
                .padding(.horizontal, -MB.Space.l)
                .padding(.top, -MB.Space.l)
            layout {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(shownName).mbText(.name, color: trade == nil && draft.name.isEmpty ? MB.inkFaint : MB.ink)
                    Text((trade?.name ?? "No trade yet") + " · " + (summary?.cityName ?? "")).mbText(.caption, color: MB.inkSoft)
                }
                .padding(.leading, large ? 0 : MB.Space.touch + MB.Space.s)
                .padding(.top, large ? MB.Space.m : 0)
                if !large { Spacer(minLength: MB.Space.s) }
                VStack(alignment: large ? .leading : .trailing, spacing: MB.Space.xxs) {
                    if let currency = summary?.currency {
                        MBRollingFigure(value: summary?.plan?.payToday ?? 0, currency: currency, role: .cardFigure, kind: .cost)
                    }
                    Text("paid today").mbText(.micro, color: MB.inkFaint)
                }
            }
            .padding(.top, MB.Space.s)
            Spacer(minLength: 0)
        }
        .mbCard()
        .frame(height: large ? nil : 168)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var band: some View {
        if let trade {
            MBPictureBand(art: .cell(sheet: "premises", cell: trade.premisesKey), kind: trade.sector, height: 84)
                .overlay(alignment: .bottomLeading) {
                    MBCrestWell(art: .file("trade.\(trade.id)"), size: .s44, label: trade.name).offset(x: MB.Space.l, y: 22)
                }
                .animation(MBMotion.fade, value: trade.id)
        } else {
            Rectangle().fill(MB.well).frame(height: 84)
        }
    }
}
