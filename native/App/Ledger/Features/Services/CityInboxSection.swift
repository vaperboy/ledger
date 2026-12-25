import SwiftUI
import GameCore
import Simulation

struct CityInboxSection: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var pending: PendingAction?

    private var model: CityServicesModel { CityServicesModel.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let engine = store.engine, let inbox = model.inbox {
                ForEach(CityServiceReads.reminders(inbox, engine: engine).filter { $0.job.stage == "waiting" }) { (r: CityServiceReminder) in reminder(r) }
                ForEach(CityServiceReads.offers(inbox, engine: engine)) { (o: CityServiceOfferRead) in offer(o, engine) }
                ForEach(model.agentJobs.filter { $0.status == "asked" }) { (j: CityAgentJob) in agency(j) }
                ForEach(model.more?.repeatable ?? []) { (o: CityServiceOffer) in weekly(o, engine) }
            }
        }
        .mbConfirm($pending)
        .task { if let online { await model.refresh(online, store: store) } }
    }

    private func reminder(_ r: CityServiceReminder) -> some View {
        Button { store.push(.cityServices(.job(r.job.id))) } label: {
            HStack(spacing: MB.Space.m) {
                CityServiceIcon(icon: .wrench)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Your building should be serviced").mbText(.name, color: MB.ink)
                    Text("\(r.name) at \(r.job.address). \(CityServiceText.left(r.hoursLeft)) left.").mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
            }
            .padding(MB.Space.l)
            .mbCard()
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("inbox-service-job")
    }

    private func line(_ o: CityServiceOfferRead) -> String {
        switch o.offer.sort {
        case "call": return "Asks your company to do a job: \(o.what.lowercased())."
        case "bid": return "Offers to do the job on your building: \(o.what.lowercased())."
        case "order": return "Offers to deliver \(o.what)."
        default: return "Offers your business a \(o.what.lowercased())."
        }
    }

    private func addressed(_ o: CityServiceOfferRead, _ engine: GameEngine) -> String? {
        engine.state.companies.first { CityServiceReads.key($0.id) == o.offer.toCompany }?.name
    }

    private func offer(_ o: CityServiceOfferRead, _ engine: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.m) {
                if let trade = o.offer.fromTrade { CityServiceTradeArt(trade: trade) }
                VStack(alignment: .leading, spacing: 0) {
                    Text(o.from).mbText(.cardTitle, color: MB.ink).lineLimit(2)
                    if let mine = addressed(o, engine) { Text("Offer to \(mine)").mbText(.caption, color: MB.brass).lineLimit(1) }
                }
            }
            Text(line(o)).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: MB.Space.m) {
                CityServiceFigure(value: engine.homeCurrency.amount(o.total), label: o.offer.sort == "order" ? "in all" : "for one job")
                if let rating = o.offer.rating, let count = o.offer.ratings, count > 0 {
                    CityServiceFigure(value: "\(rating.formatted(.number.precision(.fractionLength(1)))) of 5", label: count == 1 ? "1 review" : "\(count) reviews")
                }
                CityServiceFigure(value: CityServiceText.left(o.hoursLeft), label: "to answer")
            }
            HStack(spacing: MB.Space.s) {
                Button("Decline") { run(.answer(offer: o.offer.id, accept: false), "Declined.") }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("inbox-service-decline")
                Button("Accept") { accept(o, engine) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("inbox-service-accept")
            }
            if (o.offer.sort == "service" || o.offer.sort == "order"), let company = o.offer.fromCompany {
                Button("Mute this company") { run(.mute(from: o.offer.fromID, company: company, on: true), "Muted.") }
                    .buttonStyle(MBQuietButtonStyle())
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("inbox-service-mute")
            }
        }
        .padding(MB.Space.l)
        .mbCard()
        .disabled(model.sending)
    }

    private func agency(_ j: CityAgentJob) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(j.`let` == true ? "Home to let" : "Home to sell").mbText(.cardTitle, color: MB.ink)
            Text("An owner asks your agency to \(j.`let` == true ? "let" : "sell") \(j.title).").mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: MB.Space.s) {
                Button("Decline") { run(.answerAgent(mandate: j.id, accept: false), "Declined.") }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                Button("Accept") { run(.answerAgent(mandate: j.id, accept: true), "The home is on your list.") }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("inbox-agent-accept")
            }
        }
        .padding(MB.Space.l)
        .mbCard()
        .disabled(model.sending)
    }

    private func weekly(_ o: CityServiceOffer, _ engine: GameEngine) -> some View {
        HStack(spacing: MB.Space.m) {
            CityServiceIcon(icon: .check, tint: MB.gain)
            VStack(alignment: .leading, spacing: 0) {
                Text(o.fromName ?? "A business").mbText(.name, color: MB.ink).lineLimit(2)
                Text("You accepted their \(CityServiceReads.jobName(o.kind).lowercased()).").mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Make it weekly") {
                    pending = PendingAction(title: "Make it weekly", message: "You pay \(CityServiceText.money(o.price, engine)) every 7 days. Either side can end it.",
                                            button: "Make it weekly", alwaysAsk: true) { run(.standing(offer: o.id), "Weekly deal started.") }
                }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("inbox-service-weekly")
            }
            Spacer(minLength: 0)
        }
        .padding(MB.Space.l)
        .mbCard()
    }

    private func accept(_ o: CityServiceOfferRead, _ engine: GameEngine) {
        let paying: Bool = o.offer.sort != "call"
        pending = PendingAction(title: "Accept the offer", message: paying ? "You pay \(engine.homeCurrency.amount(o.total))." : "You do the job and are paid \(engine.homeCurrency.amount(o.total)).",
                                button: "Accept", alwaysAsk: true) { run(.answer(offer: o.offer.id, accept: true), "Accepted.") }
    }

    private func run(_ action: CityServiceAction, _ done: String) {
        guard let online else { return }
        Task { await model.send(action, done: done, online: online, store: store) }
    }
}
