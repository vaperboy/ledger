import SwiftUI
import GameCore
import Countries
import Simulation

struct MakeOfferSheet: View {
    var seller: String
    var targets: OfferTargets
    var preselected: String?
    var onSent: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var picked: String?
    @State private var typed = ""
    @State private var refusal: String?
    @State private var sending = false

    private var target: OfferTarget? {
        let wanted: String? = picked ?? preselected ?? targets.targets.first?.id
        return targets.targets.first { (t: OfferTarget) -> Bool in t.id == wanted }
    }

    private var amount: Double { Double(typed.filter(\.isNumber)) ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            list
            MBField(text: $typed, placeholder: "Your offer", prefix: store.engine?.homeCurrency.country.currencySymbol ?? "", isAmount: true)
                .accessibilityIdentifier("offer-amount")
            Text("The money is held until they answer, for up to 7 days.").mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if let refusal { Text(refusal).mbText(.caption, color: MB.caution).accessibilityIdentifier("offer-refusal") }
            Button("Send offer") { send() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(amount <= 0 || target == nil || sending)
                .accessibilityIdentifier("offer-send")
        }
    }

    private var list: some View {
        MBRowStack(inset: 0) {
            ForEach(targets.targets) { (t: OfferTarget) in row(t) }
        }
    }

    private func row(_ t: OfferTarget) -> some View {
        let on: Bool = t.id == target?.id
        return Button {
            MBHaptics.play(.tick)
            picked = t.id
        } label: {
            MBRow(title: title(t), subtitle: subtitle(t), leading: { EmptyView() }) {
                MBIconView(.check, size: 20, color: MB.brass).opacity(on ? 1 : 0)
            }
            .frame(minHeight: MB.Space.touch)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("offer-target-\(t.id)")
    }

    private func title(_ t: OfferTarget) -> String {
        t.share < 0.9999 ? Figures.percent(t.share, decimals: 0) + " of " + t.name : t.name
    }

    private func subtitle(_ t: OfferTarget) -> String {
        guard let ask = t.ask, let e = store.engine else { return "Not listed for sale" }
        return "Listed for " + OfferMoney.text(ask, e)
    }

    private func send() {
        guard let t = target, let e = store.engine else { return }
        let value: Double = OfferMoney.server(typed: amount, e)
        sending = true
        refusal = nil
        Task {
            let why: String? = await PrivateOffersModel.shared.make(kind: t.kind, seller: seller, target: t.id, amount: value, online: online, store: store)
            sending = false
            if let why {
                refusal = why
                MBHaptics.play(.refuse)
            } else {
                MBHaptics.play(.sealThud)
                store.show("Offer sent.", tone: "good")
                onSent()
            }
        }
    }
}

enum PrivateOfferWords {
    static func daysLeft(_ days: Int) -> String {
        if days <= 0 { return "Ends today" }
        return days == 1 ? "1 real day left" : "\(days) real days left"
    }

    static func headline(waiting: Int, count: Int) -> String {
        if waiting == 0 { return count == 0 ? "No offers right now" : "Nothing waits for you" }
        return waiting == 1 ? "1 offer waits for you" : "\(waiting) offers wait for you"
    }

    static func title(_ o: PrivateOffer, amount: String, counter: String?) -> String {
        switch o.status {
        case "open", "countered":
            if let counter { return o.selling ? "You asked \(counter)" : "\(o.otherName) asks \(counter)" }
            return o.selling ? "\(o.otherName) offers \(amount)" : "You offered \(amount)"
        case "agreed": return o.selling ? "\(o.otherName) says yes to \(counter ?? amount)" : "Waiting for \(o.otherName)"
        case "accepted": return "Sold"
        case "declined": return "Declined"
        case "withdrawn": return "Taken back"
        default: return "Ended"
        }
    }

    static func waits(_ o: PrivateOffer) -> Bool { (o.selling && o.status == "open") || (!o.selling && o.status == "countered") }

    static func others(_ names: [String]) -> String {
        guard !names.isEmpty else { return "" }
        var unique: [String] = []
        for n in names where !unique.contains(n) { unique.append(n) }
        let who: String = unique.count == 1 ? unique[0] : unique.dropLast().joined(separator: ", ") + " and " + unique[unique.count - 1]
        return names.count == 1 ? "1 more waits for \(who)." : "\(names.count) more wait for \(who)."
    }

    static func rowTitle(count: Int, first: String) -> String { count == 1 ? first : "Private offers, \(count)" }

    static func sentence(_ o: PrivateOffer, amount: String, counter: String?) -> String {
        title(o, amount: amount, counter: counter) + " for " + o.title + "."
    }

    static func urgent(_ offers: [PrivateOffer]) -> PrivateOffer? {
        let live: [PrivateOffer] = offers.filter(\.isLive)
        let waiting: [PrivateOffer] = live.filter { (o: PrivateOffer) -> Bool in waits(o) }
        return (waiting.isEmpty ? live : waiting).min { $0.daysLeft < $1.daysLeft }
    }
}

struct PrivateOffersList: View {
    @Binding var chosen: String?
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var pending: PendingAction?
    @State private var showFinished = false
    @Environment(\.mbPalette) private var palette

    private var model: PrivateOffersModel { PrivateOffersModel.shared }
    private var live: [PrivateOffer] { model.offers.filter(\.isLive).sorted { PrivateOfferWords.waits($0) && !PrivateOfferWords.waits($1) } }
    private var finished: [PrivateOffer] { model.offers.filter { (o: PrivateOffer) -> Bool in !o.isLive } }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let id = chosen, let o = model.offers.first(where: { $0.id == id }) {
                PrivateOfferCard(offer: o, busy: model.busy.contains(o.id), ask: { (p: PendingAction) in pending = p })
            } else {
                list
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { await model.refresh(online, store: store) }
        .mbConfirm($pending)
    }

    @ViewBuilder private var list: some View {
        let first: PrivateOffer? = live.first { (o: PrivateOffer) -> Bool in PrivateOfferWords.waits(o) }
        let waitingOnThem: [String] = live.filter { (o: PrivateOffer) -> Bool in !PrivateOfferWords.waits(o) }.map(\.otherName)
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(PrivateOfferWords.headline(waiting: model.waiting, count: live.count)).mbText(.pageTitle)
                .accessibilityAddTraits(.isHeader)
            if !waitingOnThem.isEmpty { Text(PrivateOfferWords.others(waitingOnThem)).mbText(.body, color: MB.inkSoft) }
        }
        .fixedSize(horizontal: false, vertical: true)
        if model.offers.isEmpty {
            Text("When a player wants to buy one of your companies, or answers your offer, it shows here.")
                .mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let first { featured(first) }
        ForEach(live.filter { $0.id != first?.id }) { (o: PrivateOffer) in row(o) }
        if !finished.isEmpty {
            finishedRow
            if showFinished { ForEach(finished) { (o: PrivateOffer) in row(o) } }
        }
    }

    private func money(_ v: Double) -> String {
        store.engine.map { (e: GameEngine) -> String in OfferMoney.text(v, e) } ?? ""
    }

    private func time(_ o: PrivateOffer) -> some View {
        HStack(spacing: MB.Space.xs) {
            if o.status != "agreed" { MBIconView(.clock, size: MB.Icon.s, color: MB.brass) }
            Text(o.status == "agreed" ? "Agreed" : PrivateOfferWords.daysLeft(o.daysLeft)).mbText(.caption, color: MB.brass)
        }
        .fixedSize()
    }

    private func featured(_ o: PrivateOffer) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                TeamInitials(name: o.otherName, size: InboxMetrics.disc)
                Spacer(minLength: MB.Space.s)
                time(o)
            }
            Text(PrivateOfferWords.title(o, amount: money(o.amount), counter: o.counter.map { money($0) }) + " for " + o.title)
                .mbText(.momentTitle)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                MBHaptics.play(.tick)
                chosen = o.id
            } label: {
                Text("See the offer").frame(maxWidth: .infinity)
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("offer-row-\(o.id)")
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(palette.look.accent.opacity(0.07)))
    }

    private var finishedRow: some View {
        Button {
            MBHaptics.play(.tick)
            withAnimation(MBMotion.enter) { showFinished.toggle() }
        } label: {
            HStack(spacing: MB.Space.s) {
                Text("Finished offers").mbText(.bodyStrong)
                Spacer(minLength: MB.Space.s)
                Text("\(finished.count)").mbText(.body, color: MB.inkSoft)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft).rotationEffect(.degrees(showFinished ? 90 : 0))
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("offers-finished")
    }

    private func row(_ o: PrivateOffer) -> some View {
        Button {
            MBHaptics.play(.tick)
            chosen = o.id
        } label: {
            VStack(spacing: MB.Space.m) {
                HStack(alignment: .top, spacing: InboxMetrics.gap) {
                    TeamInitials(name: o.otherName, size: InboxMetrics.disc)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                            Text(o.otherName).mbText(.name)
                            Spacer(minLength: MB.Space.s)
                            if o.isLive { time(o) }
                        }
                        Text(PrivateOfferWords.sentence(o, amount: money(o.amount), counter: o.counter.map { money($0) }))
                            .mbText(.caption, color: MB.inkSoft)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                MBHairline()
            }
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("offer-row-\(o.id)")
    }
}

private struct PrivateOfferCard: View {
    var offer: PrivateOffer
    var busy: Bool
    var ask: (PendingAction) -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var countering = false
    @State private var typed = ""
    @State private var refusal: String?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(offer.otherName).mbText(.name)
                if offer.isLive {
                    HStack(spacing: MB.Space.xs) {
                        MBIconView(.clock, size: MB.Icon.s, color: MB.brass)
                        Text(PrivateOfferWords.daysLeft(offer.daysLeft) + (PrivateOfferWords.waits(offer) ? " to answer" : "")).mbText(.caption, color: MB.brass)
                    }
                }
            }
            Text(PrivateOfferWords.title(offer, amount: money(offer.amount), counter: offer.counter.map { money($0) })).mbText(.pageTitle)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(line).mbText(.body).fixedSize(horizontal: false, vertical: true)
            if offer.counter != nil { figure(offer.selling ? "\(offer.otherName) offered" : "You offered", money(offer.amount)) }
            if let refusal { Text(refusal).mbText(.caption, color: MB.caution) }
            if countering { counterEntry }
            if offer.isLive && !countering { choices }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(busy)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("offer-\(offer.id)")
    }

    private func money(_ v: Double) -> String {
        store.engine.map { (e: GameEngine) -> String in OfferMoney.text(v, e) } ?? ""
    }

    private var line: String {
        switch offer.status {
        case "open", "countered":
            return "For " + offer.title + (offer.selling ? ". No answer means no sale." : ". The money is held until they answer.")
        case "agreed":
            return offer.selling ? "Accept to finish the sale of " + offer.title + "." : "You two agreed. Now \(offer.otherName) finishes the sale of \(offer.title)."
        default: return offer.title
        }
    }

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(label).mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(value).mbText(.name)
            }
            MBHairline()
        }
        .accessibilityElement(children: .combine)
    }

    private var choices: some View {
        VStack(spacing: MB.Space.s) {
            if offer.selling {
                if offer.status == "open" || offer.status == "agreed" {
                    primary("Accept " + money(offer.counter ?? offer.amount), id: "offer-accept") {
                        confirm("Sell \(offer.title) to \(offer.otherName)?", "Price " + money(offer.counter ?? offer.amount) + ". This cannot be undone.", "Sell", .accept)
                    }
                    HStack(spacing: MB.Space.s) {
                        if offer.status == "open" && offer.counter == nil {
                            secondary("Name your price", id: "offer-counter") { countering = true }
                        }
                        secondary("Decline", id: "offer-decline") { run(.decline) }
                    }
                }
            } else if offer.status == "countered" {
                primary("Accept the price", id: "offer-accept-counter") {
                    confirm("Buy \(offer.title) for \(money(offer.counter ?? offer.amount))?",
                            offer.kind == "company" ? "The money is held until \(offer.otherName) finishes the sale. Until then you can take it back." : "This cannot be undone.",
                            "Buy", .acceptCounter)
                }
                secondary("Decline", id: "offer-decline-counter") { run(.declineCounter) }
            } else {
                secondary("Take back the offer", id: "offer-withdraw") { run(.withdraw) }
            }
        }
    }

    private func primary(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier(id)
    }

    private func secondary(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            .accessibilityIdentifier(id)
    }

    private var counterEntry: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("What is your price?").mbText(.momentTitle)
            Text("You can ask once. \(offer.otherName) then says yes or no.").mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            MBField(text: $typed, placeholder: "Your price", prefix: store.engine?.homeCurrency.country.currencySymbol ?? "", isAmount: true)
                .accessibilityIdentifier("offer-counter-amount")
            primary("Send price", id: "offer-counter-send") {
                guard let e = store.engine, let v = Double(typed.filter(\.isNumber)), v > 0 else { return }
                countering = false
                run(.counter, counter: OfferMoney.server(typed: v, e))
            }
        }
    }

    private func confirm(_ title: String, _ message: String, _ button: String, _ action: OfferAction) {
        ask(PendingAction(title: title, message: message, button: button, alwaysAsk: true) { run(action) })
    }

    private func run(_ action: OfferAction, counter: Double? = nil) {
        refusal = nil
        Task {
            let why: String? = await PrivateOffersModel.shared.answer(offer, action, counter: counter, online: online, store: store)
            if let why {
                refusal = why
                MBHaptics.play(.refuse)
            }
        }
    }
}
