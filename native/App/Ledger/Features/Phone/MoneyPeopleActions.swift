import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation
import Employees

private func managerFace(_ id: Int) -> String {
    FaceKey(sheet: .suits, cell: Int(ArtLibrary.stableHash("fundmanager.\(id)") % 169)).string
}

private func percentText(_ v: Double) -> String { String(format: "%.1f%%", v * 100) }

private func iconWell(_ icon: MBIcon) -> some View {
    MBIconView(icon, size: 18, color: MB.brass)
        .frame(width: 36, height: 36)
        .mbWell(radius: MB.Radius.thumb)
}

private func amountBinding(_ amount: Binding<Double>) -> Binding<String> {
    Binding(
        get: { amount.wrappedValue > 0 ? String(Int(amount.wrappedValue)) : "" },
        set: { (text: String) -> Void in amount.wrappedValue = Double(text.filter { $0.isNumber }) ?? 0 }
    )
}

private func currencySign(_ cur: Currency) -> String {
    String(cur.format(0).prefix(while: { !$0.isNumber }))
}

struct HostingVenueLine: Identifiable, Equatable {
    var id: Int
    var name: String
    var cost: Double
    var art: MBArtKey?
}

struct HostingGuestLine: Identifiable, Equatable {
    var id: Int
    var title: String
    var detail: String
    var guest: StaffPerks.HostGuest
}

struct HostingSummary: Equatable {
    static func == (a: HostingSummary, b: HostingSummary) -> Bool {
        a.guests == b.guests && a.venues == b.venues && a.currency.country.currencyCode == b.currency.country.currencyCode
    }

    var guests: [HostingGuestLine]
    var venues: [HostingVenueLine]
    var currency: Currency

    static func build(_ engine: GameEngine, onlyRival: Int?) -> HostingSummary {
        let list: [StaffPerks.GuestOption] = engine.hostingGuests.filter { (g: StaffPerks.GuestOption) -> Bool in
            guard let r = onlyRival else { return true }
            if case .rival(_, let rid) = g.guest { return rid == r }
            return false
        }
        let guests: [HostingGuestLine] = list.enumerated().map { (n: Int, g: StaffPerks.GuestOption) -> HostingGuestLine in
            HostingGuestLine(id: n, title: g.title.tidyMoney, detail: g.detail + (g.hostedLately ? " · hosted lately" : ""), guest: g.guest)
        }
        let venues: [HostingVenueLine] = engine.hostingVenues.map { (v: Luxury.Piece) -> HostingVenueLine in
            HostingVenueLine(id: v.id, name: v.item.name, cost: engine.hostingCost(pieceID: v.id) ?? 0, art: nil)
        }
        return HostingSummary(guests: guests, venues: venues, currency: engine.homeCurrency)
    }
}

struct HostingSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var onlyRival: Int? = nil
    @State private var pending: PendingAction?
    @State private var hostingGuest: HostingGuestLine?
    @State private var summary: HostingSummary?

    var body: some View {
        Group {
            if let summary, !summary.venues.isEmpty && !summary.guests.isEmpty {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text("Host a deal").mbText(.cardTitle)
                    ForEach(summary.guests) { g in
                        MBRow(title: g.title, subtitle: g.detail, leading: { iconWell(.team) }, trailing: {
                            Button("Host") { hostingGuest = g }
                                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                                .accessibilityIdentifier("host-\(g.id)")
                        })
                    }
                }
                .mbCard()
                .mbSheet(item: $hostingGuest, title: { _ in "Where to host" }, detent: .fit) { (g: HostingGuestLine) in
                    venueList(g, summary.venues, summary.currency)
                }
                .mbConfirm($pending)
            }
        }
        .task(id: store.engine?.state.week ?? 0) { summary = HostingSummary.build(engine, onlyRival: onlyRival) }
    }

    private func venueList(_ g: HostingGuestLine, _ venues: [HostingVenueLine], _ cur: Currency) -> some View {
        VStack(spacing: 0) {
            ForEach(venues) { v in
                Button { choose(v, g) } label: {
                    MBRow(title: v.name, leading: { venuePicture(v) }, trailing: { MBMoney(amount: v.cost, currency: cur, role: .rowFigure, kind: .cost) })
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private func venuePicture(_ v: HostingVenueLine) -> some View {
        if let art = v.art {
            MBArt(art)
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
        } else {
            iconWell(.diamond)
        }
    }

    private func choose(_ v: HostingVenueLine, _ g: HostingGuestLine) {
        hostingGuest = nil
        askToHost(v, g)
    }

    private func askToHost(_ v: HostingVenueLine, _ g: HostingGuestLine) {
        let cur: Currency = engine.homeCurrency
        let effect: String = "The evening is paid from your cash. For about three months the guests deal with you on better terms: buyers come sooner and applicants come keener."
        pending = PendingAction(title: "Host \(g.title) on \(v.name)?", message: effect, button: "Host for \(cur.tidyShort(v.cost))",
                                amount: v.cost, currency: cur, risk: "It does not guarantee a deal, and the effect fades.") {
            switch store.act({ $0.hostDeal(pieceID: v.id, guest: g.guest) }) {
            case .ok(let title, _)?: store.show(title, tone: "good")
            case .away?: store.show("That piece is away.", tone: "warn")
            case .wait?: store.show("You hosted on it a few weeks ago.", tone: "warn")
            case .notEnoughCash?: MBHaptics.play(.refuse); store.show("Not enough cash for the evening.", tone: "warn")
            default: store.show("Not possible.", tone: "warn")
            }
            summary = HostingSummary.build(engine, onlyRival: onlyRival)
        }
    }
}

struct LendPersonLine: Identifiable, Equatable {
    var id: String
    var name: String
    var detail: String
    var companyID: Int
    var staffID: Int?
}

struct LendSummary: Equatable {
    var lentTo: String?
    var until: String
    var lendable: Bool
    var people: [LendPersonLine]
    var weeks: Int

    static func build(_ engine: GameEngine, piece: Luxury.Piece, weeks: Int) -> LendSummary {
        let lent = engine.lentTo(pieceID: piece.id)
        let people: [LendPersonLine] = engine.rewardCandidates.map { (r: StaffPerks.Reward) -> LendPersonLine in
            LendPersonLine(id: r.id, name: r.name, detail: r.companyName + (r.isManager ? " · manager" : "") + (r.rewardedLately ? " · rewarded lately" : ""),
                           companyID: r.companyID, staffID: r.staffID)
        }
        return LendSummary(lentTo: lent?.name, until: lent.map { GameCalendar.monthString(week: $0.until) } ?? "",
                           lendable: engine.lendablePieces.contains(where: { $0.id == piece.id }), people: people, weeks: weeks)
    }
}

struct LendPieceSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var piece: Luxury.Piece
    @State private var summary = LendSummary(lentTo: nil, until: "", lendable: false, people: [], weeks: 1)
    @State private var choosing = false
    private var weeks: Int { ["cars": 26, "homes": 2, "yachts": 1, "estates": 1][piece.item.category] ?? 1 }

    var body: some View {
        Group {
            if let name = summary.lentTo {
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    MBStatusPill(text: "Away until " + summary.until, state: .closed)
                    Text("Lent to \(name)").mbText(.caption)
                }
                .padding(.top, MB.Space.s)
            } else if summary.lendable && !summary.people.isEmpty {
                Button("Lend to a manager or star worker") { choosing = true }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .padding(.top, MB.Space.s)
            }
        }
        .animation(MBMotion.timed(.easeInOut, 0.15), value: summary.lentTo)
        .mbSheet(isPresented: $choosing, title: "Lend to", detent: .fit) {
            VStack(spacing: 0) {
                ForEach(summary.people) { r in
                    Button { choosing = false; lend(r) } label: { MBRow(title: r.name, subtitle: r.detail) }
                        .buttonStyle(.plain)
                }
            }
        }
        .task(id: store.engine?.state.week ?? 0) { summary = LendSummary.build(engine, piece: piece, weeks: weeks) }
    }

    private func lend(_ r: LendPersonLine) {
        switch store.act({ $0.lendPiece(pieceID: piece.id, companyID: r.companyID, staffID: r.staffID) }) {
        case .ok(let name)?:
            store.show("\(name) has the \(piece.item.name.lowercased()). Away for about \(weeks) week\(weeks == 1 ? "" : "s").", tone: "good")
        default: store.show("Not possible.", tone: "warn")
        }
        summary = LendSummary.build(engine, piece: piece, weeks: weeks)
    }
}

struct FundManagerLine: Equatable {
    var id: Int
    var name: String
    var mandateTitle: String
    var feeText: String
    var balance: Double
    var cost: Double
    var result: Double
}

struct FundCandidateLine: Identifiable, Equatable {
    var id: Int
    var name: String
    var line: String
    var fee: Double
}

struct FundManagerSummary: Equatable {
    static func == (a: FundManagerSummary, b: FundManagerSummary) -> Bool {
        a.hired == b.hired && a.candidates == b.candidates && a.cash == b.cash && a.currency.country.currencyCode == b.currency.country.currencyCode
    }

    var hired: FundManagerLine?
    var candidates: [FundCandidateLine]
    var cash: Double
    var currency: Currency

    static func build(_ engine: GameEngine) -> FundManagerSummary {
        let hired: FundManagerLine? = engine.fundManager.map { (a: FinanceManager.Account) -> FundManagerLine in
            FundManagerLine(id: a.personID, name: a.name, mandateTitle: a.mandate.title, feeText: percentText(a.fee), balance: a.balance, cost: a.cost, result: a.result)
        }
        let cands: [FundCandidateLine] = FinanceManager.candidates(engine.state).map { (c: FinanceManager.Candidate) -> FundCandidateLine in
            FundCandidateLine(id: c.id, name: c.name,
                              line: "Age \(c.age) · \(GameEngine.cvImpression(claimed: c.claimedSkill, experience: c.yearsClaimed)) · fee \(percentText(c.fee))", fee: c.fee)
        }
        return FundManagerSummary(hired: hired, candidates: cands, cash: engine.state.cash, currency: engine.homeCurrency)
    }
}

extension MBTalkRouter {
    static func fundManagerTalk(_ c: FundCandidateLine, mandate: FinanceManager.Mandate, amount: Double, currency: Currency) -> MBTalk {
        let party = MBTalkParty(name: c.name, role: "Fund manager", face: .face(managerFace(c.id)))
        let id = "fundmanager.\(c.id)"
        let pitch = MBChatMessage(id: "\(id).0", kind: .theirs, sender: party,
                                  text: "Hand me \(currency.tidyShort(amount)) under a \(mandate.title.lowercased()) mandate and I will invest it in the index for \(percentText(c.fee)) a year.")
        let figures = MBChatMessage(id: "\(id).1", kind: .figures, sender: party,
                                    figures: [MBChatFigure(label: "Fee a year", value: amount * c.fee, currency: currency.country.currencyCode, tone: .loss)])
        let offer = MBChatMessage(id: "\(id).2", kind: .offer, sender: party,
                                  offer: MBChatOffer(kindLine: "Money handed over", amount: amount,
                                                     details: [MBChatOffer.Detail(label: "Mandate", value: mandate.title), MBChatOffer.Detail(label: "Fee", value: percentText(c.fee) + " a year"), MBChatOffer.Detail(label: "Profile", value: c.line)]))
        let options: [MBChatOption] = [
            MBChatOption(id: "hire", title: "Hire for \(percentText(c.fee)) a year", consequence: "Costs \(currency.tidyShort(amount))", role: .positive, cost: amount, holds: true),
            MBChatOption(id: "later", title: "Not now", role: .postpone)
        ]
        return MBTalk(id: id, kind: .hiring, party: party, title: c.name, status: .needsAnswer, messages: [pitch, figures, offer], options: options)
    }
}

struct FundManagerCard: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    @State private var amount = 0.0
    @State private var mandate = FinanceManager.Mandate.balanced
    @State private var pending: PendingAction?
    @State private var talk: MBTalk?
    @State private var talkCandidate: FundCandidateLine?
    @State private var summary: FundManagerSummary?

    private func note(_ m: FinanceManager.Mandate) -> String {
        switch m {
        case .cautious: return "Follows about half of the market's moves. Small swings, a modest steady return."
        case .balanced: return "Follows most of the market. Moderate swings."
        case .aggressive: return "Follows the market and then some. The best years are big and so are the bad ones."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let summary {
                if let h = summary.hired { hiredView(h, summary) } else { hireView(summary) }
            }
        }
        .mbConfirm($pending)
        .fullScreenCover(item: $talk) { (t: MBTalk) in
            MBChatScreen(talk: t, onAnswer: { (o: MBChatOption) -> MBTalkStep? in answer(o) }, onSend: nil)
        }
        .task(id: store.engine?.state.week ?? 0) { refresh() }
    }

    private func refresh() { summary = FundManagerSummary.build(engine) }

    private func hiredView(_ h: FundManagerLine, _ summary: FundManagerSummary) -> some View {
        let cur = summary.currency
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.m) {
                    MBPortrait(face: .face(managerFace(h.id)), name: h.name, mood: nil, size: .m, label: h.name)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(h.name).mbText(.name)
                        Text("Fund manager · \(h.mandateTitle) · fee \(h.feeText) a year").mbText(.caption)
                    }
                }
                HStack(alignment: .top, spacing: MB.Space.l) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Managed").mbText(.caption)
                        MBRollingFigure(value: h.balance, currency: cur, role: .cardFigure, kind: .amount, feedback: false)
                    }
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Your account").mbText(.caption)
                        MBRollingFigure(value: summary.cash, currency: cur, role: .cardFigure, kind: .amount, feedback: true)
                    }
                }
                HStack(spacing: MB.Space.s) {
                    MBPill(text: "\(h.result >= 0 ? "+" : "−")\(percentText(abs(h.result)))", direction: h.result >= 0 ? .up : .down)
                    Text("on \(cur.tidyShort(h.cost)) handed over").mbText(.caption)
                }
            }
            .mbCard()
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Move money").mbText(.cardTitle)
                MBField(text: amountBinding($amount), prefix: currencySign(cur), isAmount: true)
                    .accessibilityIdentifier("fund-amount")
                HStack(spacing: MB.Space.s) {
                    Button("Add") { addMoney(cur) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("fund-add")
                    Button("Take out") { takeOut(cur) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                        .accessibilityIdentifier("fund-take-out")
                }
                Button("Let go") { askToLetGo() }
                    .buttonStyle(MBQuietButtonStyle(role: .destructive))
                    .accessibilityIdentifier("fund-let-go")
                Text("A gain is taxed as a capital gain when you take it out. The fee is taken from the balance, so a weak year can leave you with less than you put in.")
                    .mbText(.caption, color: MB.inkFaint)
            }
            .mbCard()
        }
    }

    private func addMoney(_ cur: Currency) {
        let a = amount
        if a > 0, store.act({ $0.addToFundManager(a) }) == true {
            store.show("\(cur.tidyShort(a)) added to what \(engine.fundManager?.name ?? "the manager") invests.", tone: "good")
            amount = 0
            withAnimation(MBMotion.roll) { refresh() }
        } else { MBHaptics.play(.refuse); store.show(a > 0 ? "Not enough cash on the current account." : "Enter an amount first.", tone: "warn") }
    }

    private func takeOut(_ cur: Currency) {
        let a = amount
        if a > 0, store.act({ $0.withdrawFromFundManager(a) }) == true {
            store.show("\(cur.tidyShort(a)) taken out and back on your account.", tone: "good")
            amount = 0
            withAnimation(MBMotion.roll) { refresh() }
        } else { MBHaptics.play(.refuse); store.show(a > 0 ? "The manager holds less than that." : "Enter an amount first.", tone: "warn") }
    }

    @ViewBuilder private func hireView(_ summary: FundManagerSummary) -> some View {
        let cur = summary.currency
        if summary.candidates.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                MBRow(title: "Let a professional invest for you", subtitle: "They put a sum in the index and charge a yearly fee on the money they manage.", leading: { iconWell(.person) })
                Button("Meet fund managers") {
                    let met = store.act { $0.fundManagerCandidates() } ?? []
                    if met.isEmpty { MBHaptics.play(.refuse); store.show("No fund manager is available to meet right now.", tone: "warn") } else { MBHaptics.play(.tick); store.show("You met \(met.count) fund managers. Choose a mandate and an amount below.", tone: "n") }
                    refresh()
                }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .accessibilityIdentifier("fund-meet")
            }
            .mbCard()
        } else {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Mandate").mbText(.caption)
                MBSegmented(selection: $mandate, items: FinanceManager.Mandate.allCases, title: { $0.title }, style: .tabs, label: "Mandate")
                Text(note(mandate)).mbText(.caption, color: MB.inkFaint)
                MBField(text: amountBinding($amount), prefix: currencySign(cur), isAmount: true)
                    .accessibilityIdentifier("fund-amount")
            }
            .mbCard()
            ForEach(Array(summary.candidates.enumerated()), id: \.element.id) { n, c in
                candidateCard(c, cur).mbStagger(n)
            }
            Text("Their claims may be exaggerated; how good they really are shows only in the results.").mbText(.caption, color: MB.inkFaint)
        }
    }

    private func candidateCard(_ c: FundCandidateLine, _ cur: Currency) -> some View {
        HStack(spacing: MB.Space.m) {
            MBPortrait(face: .face(managerFace(c.id)), name: c.name, mood: nil, size: .s, label: c.name)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(c.name).mbText(.name)
                Text(c.line).mbText(.caption)
            }
            Spacer(minLength: MB.Space.s)
            Button("Talk") {
                talkCandidate = c
                talk = MBTalkRouter.fundManagerTalk(c, mandate: mandate, amount: amount, currency: cur)
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .accessibilityIdentifier("fund-hire-\(c.id)")
        }
        .mbCard(lift: .flat)
    }

    private func answer(_ option: MBChatOption) -> MBTalkStep? {
        guard option.id == "hire", let c = talkCandidate else {
            talk = nil
            return nil
        }
        let sum: Double = amount
        let chosen: FinanceManager.Mandate = mandate
        talk = nil
        switch store.act({ $0.hireFundManager(personID: c.id, mandate: chosen, amount: sum) }) {
        case .ok?: store.show("\(c.name) now manages your money.", tone: "good"); amount = 0
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("You don't have that much available.", tone: "warn")
        case .tooSmall?: store.show("Enter an amount first.", tone: "warn")
        default: store.show("Not possible.", tone: "warn")
        }
        refresh()
        return nil
    }

    private func askToLetGo() {
        pending = PendingAction(title: "Let the fund manager go?", message: "All the managed money comes back to your account now. A gain is taxed as a capital gain when it comes back to you.", button: "Let go", destructive: true) {
            if store.act({ $0.dismissFundManager() }) == true { MBHaptics.play(.refuse); store.show("The fund manager is gone. The managed money is back in your account.", tone: "n") }
            else { store.show("You have no fund manager.", tone: "warn") }
            refresh()
        }
    }
}
