import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct TenderBid: Equatable, Hashable, Sendable, Identifiable {
    var id: String
    var companyID: Int
    var tenderID: Int
    var title: String
    var buyer: String
    var companyName: String
    var currencyCode: String
    var worthTotal: Double
    var years: Int?
    var unitsPerWeek: Double?
    var bidCost: Double
    var priceWeight: Double
    var weeksToBid: Int
    var awardWeek: Int
    var qualifies: Bool
    var reason: String?
    var myBid: Double?
    var myBidHigherQuality: Bool
    var isPublicBuyer: Bool?
    var extensions: Int
    var capacityText: String?
    var overCapacity: Bool
    var costEstimate: Double?
    var rivals: String?

    static func volume(_ t: ProjectTenders.Tender, company: Company, engine e: GameEngine) -> TenderBid {
        let q = ProjectTenders.qualification(t, company, week: e.state.week)
        let mine = t.bid(of: company.id)
        let lw = company.value("lastW")
        let cap = lw["cap"].double
        let share = cap > 0 ? t.unitsPerWeek / cap : 0
        let room = max(0, 1 - lw["util"].double)
        let load = e.contractLoad(companyID: company.id)
        let capText: String = cap > 0
            ? "\(Figures.percent(share, decimals: 0)) (with contracts \(Figures.percent((load.capacityShare + share), decimals: 0)))"
            : "\(NumberStyle.home.number(t.unitsPerWeek, decimals: 1)) units a week"
        return TenderBid(id: "\(company.id)-\(t.id)", companyID: company.id, tenderID: t.id, title: t.title, buyer: t.buyer,
                         companyName: company.name, currencyCode: e.currency(for: company).country.currencyCode, worthTotal: t.worth,
                         years: max(1, t.years), unitsPerWeek: t.unitsPerWeek, bidCost: t.bidCost, priceWeight: t.priceWeight,
                         weeksToBid: max(0, t.closesWeek - e.state.week), awardWeek: t.awardWeek, qualifies: q.ok, reason: q.ok ? nil : q.reason,
                         myBid: mine?.priceFactor, myBidHigherQuality: mine?.higherQuality ?? false, isPublicBuyer: t.isPublicBuyer,
                         extensions: t.extensions, capacityText: capText, overCapacity: cap > 0 && t.unitsPerWeek > cap * room,
                         costEstimate: nil, rivals: nil)
    }

    static func job(_ t: ProjectBoard.TenderRow, company: Company, engine e: GameEngine) -> TenderBid {
        TenderBid(id: "\(company.id)-\(t.id)", companyID: company.id, tenderID: t.id, title: t.title, buyer: t.buyer,
                  companyName: company.name, currencyCode: e.currency(for: company).country.currencyCode, worthTotal: t.worth,
                  years: nil, unitsPerWeek: nil, bidCost: t.bidCost, priceWeight: t.priceWeight, weeksToBid: t.weeksToBid,
                  awardWeek: t.awardWeek, qualifies: t.qualifies, reason: t.requirement, myBid: t.myBid,
                  myBidHigherQuality: t.myBidHigherQuality, isPublicBuyer: nil, extensions: 0, capacityText: nil,
                  overCapacity: false, costEstimate: t.costEstimate, rivals: t.rivals)
    }

    var isVolume: Bool { years != nil }
}


extension MBTalkRouter {
    static let tenderFactors: ClosedRange<Double> = 0.85...1.10

    static func tender(_ b: TenderBid, priceFactor: Double, higherQuality: Bool, currency: Currency? = nil) -> MBTalk {
        let party = MBTalkParty(name: b.buyer, role: "Tender", icon: .building)
        let id = "tender.\(b.id)"
        func money(_ v: Double) -> String { currency?.amount(v) ?? "\(Int(saturating: v))" }
        var messages: [MBChatMessage] = [
            MBChatMessage(id: id + ".0", kind: .theirs, sender: party,
                          text: "We are inviting bids for \(b.title). Bids close in \(Figures.counted(b.weeksToBid, "week", "weeks")), award \(GameCalendar.dateString(week: b.awardWeek)).")
        ]
        var details: [MBChatOffer.Detail] = [
            MBChatOffer.Detail(label: "Scored on", value: b.priceWeight >= 1 ? "Price only" : "Price \(Figures.percent(b.priceWeight, decimals: 0)) · quality \(Figures.percent(1 - b.priceWeight, decimals: 0))")
        ]
        if let years = b.years {
            details.append(MBChatOffer.Detail(label: "Term", value: "\(Figures.counted(years, "year", "years"))" + (b.extensions > 0 ? ", up to \(b.extensions) one-year extensions" : "")))
            details.append(MBChatOffer.Detail(label: "Buyer pays after", value: (b.isPublicBuyer == true ? 4 : 6).weeksText))
        }
        messages.append(MBChatMessage(id: id + ".1", kind: .offer, offer: MBChatOffer(
            kindLine: "Tender from \(b.buyer)", amount: b.worthTotal / (currency?.rate ?? 1), symbol: currency?.country.currencySymbol ?? "", details: details)))
        var figures: [MBChatFigure] = []
        if let cap = b.capacityText {
            messages.append(MBChatMessage(id: id + ".2", kind: .system, text: "Takes of your capacity: \(cap)"))
        }
        if let est = b.costEstimate { figures.append(MBChatFigure(label: "Your cost estimate", value: est / (currency?.rate ?? 1), currency: currency?.country.currencySymbol, tone: .neutral)) }
        figures.append(MBChatFigure(label: "Writing the bid costs", value: -b.bidCost / (currency?.rate ?? 1), currency: currency?.country.currencySymbol, tone: .loss))
        messages.append(MBChatMessage(id: id + ".3", kind: .figures, figures: figures))
        if let rivals = b.rivals {
            messages.append(MBChatMessage(id: id + ".4", kind: .system, text: "Other bidders: \(rivals)"))
        }
        guard b.qualifies else {
            messages.append(MBChatMessage(id: id + ".5", kind: .theirs, sender: party, text: b.reason ?? "The firm does not meet the buyer's requirements yet."))
            return MBTalk(id: id, kind: .tender, party: party, title: b.title, status: .needsAnswer, messages: messages,
                          options: [MBChatOption(id: "back", title: "Back", role: .postpone)])
        }
        if let mine = b.myBid {
            messages.append(MBChatMessage(id: id + ".5", kind: .theirs, sender: party, text: "Your bid is in at \(Figures.percent(mine, decimals: 0)) of list."))
            return MBTalk(id: id, kind: .tender, party: party, title: b.title, status: .needsAnswer, messages: messages, options: [
                MBChatOption(id: "withdraw", title: "Take the bid back", role: .refusal),
                MBChatOption(id: "back", title: "Back", role: .postpone)
            ])
        }
        messages.append(MBChatMessage(id: id + ".5", kind: .payTrack, payTrack: MBPayTrackModel(
            theirAsk: 100, yourOffer: priceFactor * 100, range: (tenderFactors.lowerBound * 100)...(tenderFactors.upperBound * 100),
            marks: [MBPayTrackModel.Mark(label: "List", value: 100)])))
        messages.append(MBChatMessage(id: id + ".6", kind: .system, text: riskText(b)))
        return MBTalk(id: id, kind: .tender, party: party, title: b.title, status: .needsAnswer, messages: messages,
                      options: options(b, higherQuality: higherQuality, currency: currency))
    }

    static func options(_ b: TenderBid, higherQuality: Bool, currency: Currency?) -> [MBChatOption] {
        let cost = currency?.amount(b.bidCost) ?? "\(Int(saturating: b.bidCost))"
        return [
            MBChatOption(id: "send", title: "Send the bid at this price", consequence: "Writing the bid costs \(cost)", role: .positive, cost: b.bidCost, holds: true),
            MBChatOption(id: "quality", title: higherQuality ? "Drop the quality promise" : "Commit to higher quality",
                         consequence: "costs about 3% more to deliver", role: .neutral),
            MBChatOption(id: "later", title: "Not now", role: .postpone)
        ]
    }

    static func riskText(_ b: TenderBid) -> String {
        var s = b.isPublicBuyer == true ? "A public buyer is a solid payer." : "A private buyer is a less certain payer: it can go under and its unpaid invoices are lost."
        if b.isVolume {
            s += " If you cannot serve the volume (below 85%) you get warnings, a penalty at six and lose the contract and some reputation at twelve."
            if b.overCapacity { s += " This is more than the room you have left, so a manager would not bid for it." }
        }
        return s
    }
}

struct TenderChatHost: View {
    var bid: TenderBid

    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var talk: MBTalk?
    @State private var factor = 1.0
    @State private var quality = false
    @State private var closingToast: String?

    private var currency: Currency? {
        guard let e = store.engine, let co = e.state.company(bid.companyID) else { return nil }
        return e.currency(for: co)
    }

    private var yearWorth: Double { bid.worthTotal * factor / Double(max(1, bid.years ?? 1)) }

    private var showsWorth: Bool { bid.qualifies && bid.myBid == nil }

    var body: some View {
        Group {
            if let talk {
                TalkScreen(talk: talk, branch: TalkBranch(answer: { (o: MBChatOption) -> MBTalkStep? in answer(o, in: talk) },
                                                          trackMoved: { (_: String, v: Double) -> Void in
                                                              let snapped = min(max((v / 5).rounded() * 5, 85), 110) / 100
                                                              withAnimation(MBMotion.roll) { factor = snapped }
                                                          }))
                    .safeAreaInset(edge: .top, spacing: 0) {
                        if showsWorth { worthStrip }
                    }
            } else {
                Color.clear
            }
        }
        .onAppear {
            guard talk == nil else { return }
            talk = MBTalkRouter.tender(bid, priceFactor: factor, higherQuality: quality, currency: currency)
        }
        .onDisappear {
            if let closingToast { store.show(closingToast, tone: "good") }
            closingToast = nil
        }
    }

    private var worthStrip: some View {
        HStack {
            Text(bid.isVolume ? "Worth a year at your price" : "Worth at your price").mbText(.caption, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            Text(currency?.compact(yearWorth) ?? "\(Int(saturating: yearWorth))")
                .mbText(.rowFigure, color: MB.inkBright).monospacedDigit()
                .contentTransition(.numericText())
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.s)
    }

    private func step(_ base: MBTalk, _ lines: [MBChatMessage], options: [MBChatOption], status: MBTalkStatus) -> MBTalkStep {
        MBTalkStep(messages: lines, options: options, status: status)
    }

    private func answer(_ option: MBChatOption, in base: MBTalk) -> MBTalkStep? {
        let n = base.messages.count
        let party = base.party
        func line(_ text: String, _ kind: MBChatMessage.Kind = .system) -> MBChatMessage {
            MBChatMessage(id: "\(base.id).r\(n)", kind: kind, sender: kind == .theirs ? party : nil, text: text)
        }
        switch option.id {
        case "later", "back":
            dismiss()
            return nil
        case "quality":
            quality.toggle()
            let note = quality ? "Higher quality promised." : "Quality promise dropped."
            return step(base, [line(note)], options: MBTalkRouter.options(bid, higherQuality: quality, currency: currency), status: .needsAnswer)
        case "withdraw":
            let ok = store.settle(store.act { $0.withdrawBid(companyID: bid.companyID, tenderID: bid.tenderID) },
                                  "Your bid is withdrawn.", same: "The bid could not be taken back: the bidding has closed.")
            return step(base, [line(ok ? "Your bid is withdrawn." : "The bid could not be taken back: the bidding has closed.")],
                        options: [], status: ok ? .resolved : .closed)
        case "send":
            let pf = factor
            let hq = quality
            let r = store.act { $0.bidOnTender(companyID: bid.companyID, tenderID: bid.tenderID, priceFactor: pf, higherQuality: hq) }
            let date = GameCalendar.dateString(week: bid.awardWeek)
            switch r {
            case .sent?:
                closingToast = "Bid sent at \(Figures.percent(pf, decimals: 0)) of list. The result comes on \(date)."
                return step(base, [line("Received. The result comes on \(date).", .theirs)], options: [], status: .waiting)
            case .notEnoughCash?:
                let cost = currency?.compact(bid.bidCost) ?? "\(Int(saturating: bid.bidCost))"
                return step(base, [line("Not enough in your account to write the bid (\(cost)).")],
                            options: MBTalkRouter.options(bid, higherQuality: quality, currency: currency), status: .needsAnswer)
            case .notQualified(let why)?:
                return step(base, [line(why)], options: [], status: .closed)
            default:
                return step(base, [line("This tender has closed.")], options: [], status: .closed)
            }
        default:
            return nil
        }
    }
}

struct TenderCard: View {
    @Environment(GameStore.self) private var store
    var bid: TenderBid
    var onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(bid.title).mbText(.name).lineLimit(2)
                    Text("\(bid.buyer) · about \(worthText)").mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                if let mine = bid.myBid {
                    MBStatusPill(text: "Bid \(Figures.percent(mine, decimals: 0))", state: .live)
                } else {
                    Text("\(bid.weeksToBid) wk to bid").mbText(.caption, color: bid.weeksToBid <= 1 ? MB.caution : MB.inkSoft)
                }
            }
            if !bid.qualifies, let reason = bid.reason {
                Text(reason).mbText(.caption, color: MB.caution)
            }
            Button(bid.myBid == nil ? "Talk bid" : "Your bid", action: onOpen)
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("tender-bid-open-\(bid.tenderID)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .animation(MBMotion.fade, value: bid.myBid)
    }

    private var worthText: String {
        guard let e = store.engine, let co = e.state.company(bid.companyID) else { return "\(Int(saturating: bid.worthTotal)) \(bid.currencyCode)" }
        return e.currency(for: co).compact(bid.worthTotal)
    }
}
