import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct TenderBid: Hashable, Sendable, Identifiable {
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

    @MainActor
    static func job(_ t: ProjectBoard.TenderRow, company: Company, engine e: GameEngine) -> TenderBid {
        TenderBid(id: "\(company.id)-\(t.id)", companyID: company.id, tenderID: t.id, title: t.title.tidyMoney, buyer: t.buyer,
                  companyName: company.name, currencyCode: company.countryCode, worthTotal: t.worth, years: nil, unitsPerWeek: nil,
                  bidCost: t.bidCost, priceWeight: t.priceWeight, weeksToBid: t.weeksToBid, awardWeek: t.awardWeek,
                  qualifies: t.qualifies, reason: t.requirement, myBid: t.myBid, myBidHigherQuality: t.myBidHigherQuality,
                  isPublicBuyer: nil, extensions: 0, capacityText: nil, overCapacity: false, costEstimate: t.costEstimate, rivals: t.rivals)
    }
}

extension MBTalkRouter {
    @MainActor
    static func tender(_ b: TenderBid, higherQuality: Bool, currency: Currency) -> MBTalk {
        let party = MBTalkParty(name: b.buyer, role: "Buyer", icon: .document)
        let id = "tender.\(b.id)"
        let date = GameCalendar.dateString(week: b.awardWeek)
        let scored = b.priceWeight >= 1 ? "Price only" : "Price \(Int(saturating: (b.priceWeight * 100).rounded()))% · quality \(Int(saturating: ((1 - b.priceWeight) * 100).rounded()))%"
        var messages: [MBChatMessage] = [
            MBChatMessage(id: "\(id).0", kind: .theirs, sender: party, text: "We are inviting bids for \(b.title). Bids close in \(b.weeksToBid.weeksText), award \(date)."),
            MBChatMessage(id: "\(id).1", kind: .offer, offer: MBChatOffer(
                kindLine: "Tender from \(b.buyer)", amount: b.worthTotal,
                details: [MBChatOffer.Detail(label: "Scored on", value: scored),
                          MBChatOffer.Detail(label: "Bids close", value: "in \(b.weeksToBid.weeksText)"),
                          MBChatOffer.Detail(label: "Award", value: date)])),
        ]
        var figures: [MBChatFigure] = []
        if let c = b.costEstimate { figures.append(MBChatFigure(label: "Your cost estimate", value: c)) }
        figures.append(MBChatFigure(label: "Writing the bid costs", value: b.bidCost, tone: .loss))
        messages.append(MBChatMessage(id: "\(id).2", kind: .figures, figures: figures))
        if let r = b.rivals { messages.append(MBChatMessage(id: "\(id).3", kind: .system, text: "Other bidders: \(r)")) }
        var options: [MBChatOption] = []
        if !b.qualifies {
            messages.append(MBChatMessage(id: "\(id).4", kind: .theirs, sender: party, text: b.reason ?? "The firm does not meet the buyer's requirements yet."))
            options = [MBChatOption(id: "back", title: "Back", role: .postpone)]
        } else if let mine = b.myBid {
            messages.append(MBChatMessage(id: "\(id).4", kind: .theirs, sender: party, text: "Your bid is in at \(Int(saturating: (mine * 100).rounded()))% of list."))
            options = [MBChatOption(id: "withdraw", title: "Take the bid back", role: .refusal), MBChatOption(id: "back", title: "Back", role: .postpone)]
        } else {
            options = priceOptions(b, higherQuality: higherQuality, currency: currency)
        }
        return MBTalk(id: id, kind: .tender, party: party, title: b.title, status: .needsAnswer, messages: messages, options: options)
    }

    @MainActor
    static func priceOptions(_ b: TenderBid, higherQuality: Bool, currency: Currency) -> [MBChatOption] {
        let cost = currency.display(b.bidCost).tidyMoney
        var out: [MBChatOption] = [0.95, 1.0, 1.05].map { (f: Double) -> MBChatOption in
            let pct = Int(saturating: (f * 100).rounded())
            return MBChatOption(id: "send.\(pct)", title: "Send the bid at \(pct)% of list", consequence: "Writing the bid costs \(cost)",
                                role: .positive, cost: b.bidCost, holds: true)
        }
        out.append(MBChatOption(id: "quality", title: higherQuality ? "Drop the quality promise" : "Commit to higher quality",
                                consequence: "costs about 3% more to deliver", role: .neutral))
        out.append(MBChatOption(id: "back", title: "Not now", role: .postpone))
        return out
    }
}

struct TenderChatHost: View {
    var bid: TenderBid

    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var talk: MBTalk?
    @State private var higherQuality = false
    @State private var counter = 0

    var body: some View {
        Group {
            if let talk {
                MBChatScreen(talk: talk, onAnswer: { (o: MBChatOption) -> MBTalkStep? in answer(o, in: talk) }, onSend: nil)
            } else {
                Color.clear
            }
        }
        .onAppear {
            guard talk == nil, let e = store.engine, let co = e.state.company(bid.companyID) else { return }
            higherQuality = bid.myBidHigherQuality
            talk = MBTalkRouter.tender(bid, higherQuality: higherQuality, currency: e.currency(for: co))
        }
    }

    private func line(_ kind: MBChatMessage.Kind, _ text: String, in base: MBTalk) -> MBChatMessage {
        counter += 1
        return MBChatMessage(id: "\(base.id).a\(counter)", kind: kind, sender: kind == .theirs ? base.party : nil, text: text)
    }

    private func answer(_ o: MBChatOption, in base: MBTalk) -> MBTalkStep? {
        guard let e = store.engine, let co = e.state.company(bid.companyID) else { return nil }
        let currency = e.currency(for: co)
        let date = GameCalendar.dateString(week: bid.awardWeek)
        switch o.id {
        case "back":
            DispatchQueue.main.async { dismiss() }
            return MBTalkStep(messages: [], options: [], status: .closed)
        case "quality":
            higherQuality.toggle()
            let note = line(.system, higherQuality ? "You will commit to higher quality." : "No quality promise.", in: base)
            return MBTalkStep(messages: [note], options: MBTalkRouter.priceOptions(bid, higherQuality: higherQuality, currency: currency), status: .needsAnswer)
        case "withdraw":
            let done = "Your bid is withdrawn."
            let same = "The bid could not be taken back: the bidding has closed."
            let ok = store.settle(store.act { $0.withdrawBid(companyID: bid.companyID, tenderID: bid.tenderID) }, done, same: same)
            return MBTalkStep(messages: [line(.system, ok ? done : same, in: base)], options: [], status: ok ? .resolved : .closed)
        default:
            guard o.id.hasPrefix("send."), let pct = Int(o.id.dropFirst(5)) else { return nil }
            let factor = Double(pct) / 100
            let hq = higherQuality
            switch store.act({ $0.bidOnTender(companyID: bid.companyID, tenderID: bid.tenderID, priceFactor: factor, higherQuality: hq) }) {
            case .sent?:
                store.show("Bid sent at \(pct)% of list. The result comes on \(date).", tone: "good")
                return MBTalkStep(messages: [line(.theirs, "Received. The result comes on \(date).", in: base)], options: [], status: .waiting)
            case .notEnoughCash?:
                let text = "Not enough cash in the company to write the bid (\(currency.display(bid.bidCost).tidyMoney))."
                return MBTalkStep(messages: [line(.system, text, in: base)], options: base.options, status: .needsAnswer)
            case .notQualified(let why)?:
                return MBTalkStep(messages: [line(.system, why, in: base)], options: [], status: .closed)
            default:
                return MBTalkStep(messages: [line(.system, "This tender has closed.", in: base)], options: [], status: .closed)
            }
        }
    }
}

struct TenderCard: View {
    @Environment(GameStore.self) private var store
    var bid: TenderBid
    var onOpen: () -> Void

    var body: some View {
        let worth: String = store.engine.flatMap { e in e.state.company(bid.companyID).map { e.currency(for: $0).short(bid.worthTotal).tidyMoney } } ?? ""
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(bid.title).mbText(.name).lineLimit(2).multilineTextAlignment(.leading)
                    Text("\(bid.buyer) · about \(worth)").mbText(.caption).lineLimit(1)
                }
                Spacer(minLength: MB.Space.s)
                if let b = bid.myBid {
                    MBStatusPill(text: "Bid \(Int(saturating: (b * 100).rounded()))%", state: .live)
                } else {
                    Text("\(bid.weeksToBid) wk to bid").mbText(.caption, color: bid.weeksToBid <= 1 ? MB.caution : MB.inkSoft)
                }
            }
            if !bid.qualifies, let r = bid.reason { Text("Needs \(r)").mbText(.caption, color: MB.caution) }
            Button(bid.myBid == nil ? "Talk bid" : "Your bid", action: onOpen)
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .accessibilityIdentifier("tender-bid-open-\(bid.tenderID)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }
}
