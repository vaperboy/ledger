import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct ContractRow: Equatable, Hashable, Sendable, Identifiable {
    var id: Int
    var name: String
    var customer: String
    var buyerIsPlayer: Bool
    var unitsPerWeek: Double
    var reliabilityWord: String
    var worthAYear: Double
    var price: Double
    var discountText: String
    var extText: String
    var weeksLeft: Int
    var paymentWeeks: Int
    var outstanding: Double
    var warnings: Int
    var higherQuality: Bool
    var endWeek: Int
    var termMonths: Int
    var monthsDone: Int
    var endPenalty: Double
}

struct OrderRow: Equatable, Hashable, Sendable, Identifiable {
    var id: String
    var customer: String
    var units: Double
    var week: Int
}

struct ContractsSummary: ScreenSummary {
    var units: Double
    var capacityShare: Double
    var worthAYear: Double
    var unpaid: Double
    var contracts: [ContractRow]
    var orders: [OrderRow]
    var tenders: [TenderBid]
    var currencyCode: String
    var now: Int
}

extension MBTalkRouter {
    static func contractWithCustomer(_ c: ContractRow, currency: Currency? = nil) -> MBTalk {
        let party = MBTalkParty(name: c.customer, role: "Customer", icon: MBIcon.document)
        let id = "contract.\(c.id)"
        func money(_ v: Double) -> String { currency?.amount(v) ?? "\(Int(saturating: v))" }
        let details: [MBChatOffer.Detail] = [
            MBChatOffer.Detail(label: "Price per unit", value: money(c.price) + c.discountText),
            MBChatOffer.Detail(label: "Term left", value: c.weeksLeft.weeksText + c.extText),
            MBChatOffer.Detail(label: "Customer pays after", value: c.paymentWeeks.weeksText),
            MBChatOffer.Detail(label: "Unpaid invoices", value: money(c.outstanding)),
            MBChatOffer.Detail(label: "Warnings", value: "\(c.warnings) of 12")
        ]
        let messages: [MBChatMessage] = [
            MBChatMessage(id: id + ".0", kind: .theirs, sender: party, text: "How can I help?"),
            MBChatMessage(id: id + ".1", kind: .offer, offer: MBChatOffer(
                kindLine: c.name, amount: c.worthAYear / (currency?.rate ?? 1), symbol: currency?.country.currencySymbol ?? "",
                unit: "a year", details: details, termTotal: c.termMonths, termDone: c.monthsDone, decision: .signed))
        ]
        return MBTalk(id: id, kind: .tender, party: party, title: c.name, status: .needsAnswer, messages: messages, options: [
            MBChatOption(id: "end", title: "End the contract",
                         consequence: "Ending it now costs a penalty of about \(money(c.endPenalty)) and hurts your name.", role: .refusal, cost: c.endPenalty, holds: true),
            MBChatOption(id: "back", title: "Back", role: .postpone)
        ])
    }
}

struct ContractChatHost: View {
    var companyID: Int
    var row: ContractRow
    var onEnded: (ContractRow) -> Void

    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var talk: MBTalk?
    @State private var ended = false

    private var currency: Currency? {
        guard let e = store.engine, let co = e.state.company(companyID) else { return nil }
        return e.currency(for: co)
    }

    var body: some View {
        Group {
            if let talk {
                TalkScreen(talk: talk, branch: TalkBranch(answer: { (o: MBChatOption) -> MBTalkStep? in answer(o, in: talk) }))
            } else {
                Color.clear
            }
        }
        .onAppear {
            guard talk == nil else { return }
            talk = MBTalkRouter.contractWithCustomer(row, currency: currency)
        }
        .onDisappear {
            if ended { onEnded(row) }
        }
    }

    private func answer(_ option: MBChatOption, in base: MBTalk) -> MBTalkStep? {
        if option.id != "end" {
            dismiss()
            return nil
        }
        let ok = store.act { $0.endContract(companyID: companyID, contractID: row.id) } == true
        ended = ok
        let text = ok ? "The contract with \(row.customer) is ended." : "The contract could not be ended."
        let line = MBChatMessage(id: "\(base.id).r\(base.messages.count)", kind: .system, text: text)
        return MBTalkStep(messages: [line], options: [], status: ok ? .resolved : .closed)
    }
}

struct CompanyContracts: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var showTenders = false
    @State private var openContract: Int? = nil
    @State private var chat: ContractRow? = nil
    @State private var leaving: Set<Int> = []

    private var currency: Currency? { store.engine.map { $0.currency(for: company) } }

    var body: some View {
        let s: ContractsSummary? = store.summary("contracts.\(company.id)") { (e: GameEngine) -> ContractsSummary in build(e) }
        Group {
            if let s { content(s) } else { Color.clear }
        }
        .navigationDestination(isPresented: $showTenders) {
            if let s { TendersPage(tenders: s.tenders, companyName: company.name) }
        }
        .navigationDestination(item: $chat) { (row: ContractRow) in
            ContractChatHost(companyID: company.id, row: row) { (done: ContractRow) -> Void in
                withAnimation(MBMotion.exit) { _ = leaving.insert(done.id) }
                let pen = store.compact(done.endPenalty, in: company)
                store.show("Contract with \(done.customer) ended. Penalty about \(pen).", tone: "n")
            }
        }
    }

    private func build(_ e: GameEngine) -> ContractsSummary {
        let id = company.id
        let now = e.state.week
        let list = e.volumeContracts(companyID: id).sorted { $0.endWeek < $1.endWeek }
        let load = e.contractLoad(companyID: id)
        let orders = e.bookedOrders(companyID: id)
        let rows: [ContractRow] = list.compactMap { (c: VolumeContracts.Contract) -> ContractRow? in
            guard let d = e.contractDetail(companyID: id, contractID: c.id) else { return nil }
            let term = max(1, (c.endWeek - c.startWeek) / 4)
            return ContractRow(
                id: c.id, name: c.name, customer: c.customer, buyerIsPlayer: c.buyerIsPlayer, unitsPerWeek: c.units,
                reliabilityWord: c.reliabilityWord,
                worthAYear: d.worthAYear, price: d.price,
                discountText: c.discount > 0.0005 ? " · \(Figures.percent(c.discount, decimals: 0)) below list" : c.discount < -0.0005 ? " · above list" : "",
                extText: c.extensionsLeft > 0 ? " · \(c.extensionsLeft) extension\(c.extensionsLeft == 1 ? "" : "s") left" : "",
                weeksLeft: d.weeksLeft, paymentWeeks: c.paymentWeeks, outstanding: d.outstanding, warnings: Int(c.warnings),
                higherQuality: c.higherQuality, endWeek: c.endWeek, termMonths: term,
                monthsDone: min(term, max(0, (now - c.startWeek) / 4)), endPenalty: 0.4 * d.price * c.units)
        }
        var tenders: [TenderBid] = []
        if e.projectBoard(companyID: id) == nil, ProjectTenders.catalog[company.type] != nil {
            tenders = ProjectTenders.openTenders(e.state, for: company).filter { $0.isVolume }
                .map { (t: ProjectTenders.Tender) -> TenderBid in TenderBid.volume(t, company: company, engine: e) }
        }
        return ContractsSummary(
            units: load.units, capacityShare: load.capacityShare,
            worthAYear: rows.reduce(0) { $0 + $1.worthAYear }, unpaid: rows.reduce(0) { $0 + $1.outstanding },
            contracts: rows,
            orders: orders.map { (o: (customer: String, units: Double, week: Int)) -> OrderRow in
                OrderRow(id: "\(o.customer)-\(o.week)", customer: o.customer, units: o.units, week: o.week)
            },
            tenders: tenders, currencyCode: e.currency(for: company).country.currencyCode, now: now)
    }

    @ViewBuilder private func content(_ s: ContractsSummary) -> some View {
        let shown = s.contracts.filter { !leaving.contains($0.id) }
        VStack(spacing: MB.Space.gutter) {
            if !shown.isEmpty || !s.orders.isEmpty { summaryCard(s, count: shown.count) }
            if !s.tenders.isEmpty { tendersRow(s.tenders.count) }
            if shown.isEmpty && s.orders.isEmpty {
                MBEmptyState(drawing: .emptyContracts, title: "None yet. Offers from business customers arrive in the Inbox.")
                    .mbCard()
                    .accessibilityIdentifier("empty-contracts")
            }
            if !shown.isEmpty {
                Text("Units not served bring warnings, then a penalty.").mbText(.caption, color: MB.inkSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(shown) { (c: ContractRow) in
                    contractCard(c)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            if !s.orders.isEmpty { ordersCard(s.orders) }
        }
        .animation(MBMotion.exit, value: leaving)
    }

    private func summaryCard(_ s: ContractsSummary, count: Int) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Promised each week").mbText(.cardTitle)
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                        Text(NumberStyle.home.number(s.units, decimals: 1)).mbText(.bigFigure).monospacedDigit()
                        Text("units").mbText(.caption, color: MB.inkSoft)
                    }
                }
                Spacer(minLength: MB.Space.s)
                MBRingGauge(value: s.capacityShare, label: "Of capacity", tone: s.capacityShare > 0.8 ? .caution : .brass, size: .s64)
            }
            HStack(spacing: MB.Space.s) {
                tile("Contracts") { Text("\(count)").mbText(.cardFigure).monospacedDigit() }
                tile("Worth a year") { figure(s.worthAYear, .amount) }
                tile("Unpaid invoices") {
                    figure(s.unpaid, .cost).foregroundStyle(MBInk(s.unpaid > 0 ? MB.caution : MB.ink))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func figure(_ v: Double, _ kind: MBMoneyKind) -> some View {
        if let currency { MBMoney(amount: v, currency: currency, role: .cardFigure, kind: kind) }
    }

    private func tile<C: View>(_ label: String, @ViewBuilder _ value: () -> C) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(label).mbText(.caption, color: MB.inkSoft)
            value()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.s)
        .mbWell()
    }

    private func tendersRow(_ count: Int) -> some View {
        Button { showTenders = true } label: {
            MBRow(title: "Tenders", subtitle: "Volume contracts you can bid for", chevron: true,
                  leading: { MBIconView(.document, size: MB.Icon.m, color: MB.brass) },
                  trailing: { Text("\(count) open").mbText(.caption, color: MB.inkSoft) })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("contracts-tenders")
    }

    private func contractCard(_ c: ContractRow) -> some View {
        let isOpen = openContract == c.id
        let warned = c.warnings > 0
        let sub = "\(c.customer)\(c.buyerIsPlayer ? " (a player)" : "") · \(NumberStyle.home.number(c.unitsPerWeek, decimals: 1)) a week · \(c.reliabilityWord.lowercased()) payer"
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                MBIconView(warned ? .warning : .document, size: MB.Icon.m, color: warned ? MB.caution : MB.brass)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(MB.well))
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(c.name).mbText(.name).lineLimit(2)
                    Text(sub).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.xxs) {
                        if let currency { MBMoney(amount: c.worthAYear, currency: currency, role: .rowFigure, kind: .amount) }
                        Text("a year").mbText(.caption, color: MB.inkSoft)
                    }
                    Text("Ends \(GameCalendar.dateString(week: c.endWeek))").mbText(.caption, color: MB.inkSoft)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                MBHaptics.play(.select)
                withAnimation(MBMotion.enter) { openContract = isOpen ? nil : c.id }
            }
            MBTermCapsules(total: c.termMonths, done: c.monthsDone)
            if warned {
                MBStatusPill(text: "\(c.warnings) warning\(c.warnings == 1 ? "" : "s")", state: c.warnings >= 6 ? .bad : .tight)
            }
            if isOpen { details(c).transition(.opacity.combined(with: .move(edge: .top))) }
            Button("Talk to \(c.customer)") { chat = c }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("contract-talk-\(c.id)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("contract-\(c.id)")
    }

    private func details(_ c: ContractRow) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            line("Price per unit", store.amount(c.price, in: company) + c.discountText)
            line("Worth a year", store.compact(c.worthAYear, in: company))
            line("Term left", c.weeksLeft.weeksText + c.extText)
            line("Customer pays after", c.paymentWeeks.weeksText)
            line("Unpaid invoices", store.compact(c.outstanding, in: company))
            line("Warnings", "\(c.warnings) of 12" + (c.higherQuality ? " · higher quality promised" : ""))
            Text("Below 85% served: a penalty at 6 warnings, cancelled at 12.").mbText(.caption, color: MB.inkSoft)
                .padding(.top, MB.Space.s)
            Text("Ending it now costs a penalty of about \(store.compact(c.endPenalty, in: company)) (10% of four weeks' business) and hurts your name.")
                .mbText(.caption, color: MB.loss).padding(.top, MB.Space.s)
        }
    }

    private func line(_ label: String, _ value: String) -> some View {
        MBRow(title: label) { Text(value).mbText(.caption, color: MB.ink).monospacedDigit().multilineTextAlignment(.trailing) }
    }

    private func ordersCard(_ orders: [OrderRow]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: MB.Space.s) {
                MBIconView(.calendar, size: MB.Icon.m, color: MB.brass)
                Text("Booked orders").mbText(.cardTitle)
            }
            ForEach(orders) { (o: OrderRow) in
                MBRow(title: "\(o.customer) · \(NumberStyle.home.number(o.units, decimals: 1)) units") {
                    Text(GameCalendar.dateString(week: o.week)).mbText(.caption, color: MB.inkSoft)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }
}

private struct TendersPage: View {
    var tenders: [TenderBid]
    var companyName: String
    @Environment(GameStore.self) private var store

    var body: some View {
        MBScroll {
            Text("Best price and quality wins; a bid costs money even when it loses.").mbText(.caption, color: MB.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(tenders) { (t: TenderBid) in
                TenderCard(bid: t) { store.push(.tenderTalk(t)) }
            }
        }
        .mbScreen(title: "Tenders", subtitle: companyName)
    }
}
