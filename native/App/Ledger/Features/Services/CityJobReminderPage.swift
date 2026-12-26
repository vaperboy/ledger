import SwiftUI
import GameCore
import Property
import Simulation

struct CityJobReminderPage: View {
    var jobID: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var providers: [CityServiceProvider] = []
    @State private var pending: PendingAction?

    private var model: CityServicesModel { CityServicesModel.shared }
    private var job: CityServiceJob? { model.inbox?.jobs.first { $0.id == jobID } }

    var body: some View {
        let held: CityServiceJob? = job
        CityServiceScreen(title: held.map { CityServiceText.noun($0.kind).capitalized + " " + CityServiceText.needs($0.kind) } ?? "Service",
                          subtitle: held?.address ?? "", identifier: "service-job-page") {
            if let held, let engine = store.engine {
                page(held, engine)
            } else {
                CityServiceNote(text: "This job is no longer open.")
            }
        }
        .mbConfirm($pending)
        .task(id: jobID) { providers = await model.read(online) { try await $0.cityServiceProviders(job: jobID) } ?? [] }
    }

    @ViewBuilder private func page(_ job: CityServiceJob, _ engine: GameEngine) -> some View {
        let hours: Int = CityServiceReads.hoursLeft(job.expiresAt, now: Date())
        let building: BuildBuildingRead? = engine.state.cityRecord(placeID: job.placeID).flatMap { $0.ref.kind == .building ? engine.buildBuilding($0.ref.id) : nil }
        if let photo = CityServiceText.photo(job.kind) {
            CompanyPageArt(height: 170) { MBArtCover(key: .file(photo)) }
                .accessibilityHidden(true)
        } else if let trade = job.trades.first {
            MBArt(EmpireArt.trade(trade), contentMode: .fit)
                .frame(maxWidth: .infinity).frame(height: 120)
                .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(MBInk(MB.well)))
                .accessibilityHidden(true)
        }
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Your \(CityServiceText.noun(job.kind)) on \(CityServiceText.street(job.address)) \(CityServiceText.needs(job.kind))")
                .mbText(.screenTitle).fixedSize(horizontal: false, vertical: true)
            Text("\(job.address). The job waits \(RealTimeWords.days(3)).").mbText(.body, color: MB.inkSoft)
        }
        HStack(alignment: .top, spacing: MB.Space.m) {
            CityServiceFigure(value: CityServiceText.money(job.market, engine), label: "usual price")
            CityServiceFigure(value: CityServiceText.left(hours), label: "left to choose", clock: .real)
            if let building { CityServiceFigure(value: "\(Int(building.condition.rounded())) of 100", label: "building condition") }
        }
        offers(engine)
        call(job, engine)
        post(job, engine)
        leave(job)
    }

    @ViewBuilder private func offers(_ engine: GameEngine) -> some View {
        let bids: [CityServiceOffer] = model.inbox?.toAnswer.filter { $0.jobID == jobID && $0.status == "open" } ?? []
        if !bids.isEmpty {
            CityServiceHeading(title: "Offers", trailing: "You pick one")
            ForEach(bids) { (offer: CityServiceOffer) in
                HStack(spacing: MB.Space.m) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(offer.fromName ?? "A business").mbText(.name, color: MB.ink).lineLimit(2)
                        Text(CityServiceText.money(offer.price, engine)).mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: MB.Space.s)
                    Button("Accept") { answer(offer, engine) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .compact))
                        .accessibilityIdentifier("service-bid-accept")
                }
                .padding(MB.Space.l)
                .mbCard(lift: .flat)
            }
        }
    }

    private func call(_ job: CityServiceJob, _ engine: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                CityServiceIcon(icon: .phone)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Call a company you know").mbText(.bodyStrong, color: MB.ink)
                    Text(job.stage == "called" ? "Waiting for their answer" : "They accept or say no").mbText(.caption, color: MB.inkSoft)
                }
            }
            MBHairline()
            if providers.isEmpty {
                CityServiceNote(text: job.freeToPost ? "No company can do this yet. Posting it is free." : "No company to call yet. Post it on the map.")
            }
            ForEach(providers.prefix(3)) { (p: CityServiceProvider) in
                HStack(spacing: MB.Space.m) {
                    CityServiceTradeArt(trade: p.trade)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(p.name).mbText(.name, color: MB.ink).lineLimit(2)
                        Text(history(p)).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                    }
                    Spacer(minLength: MB.Space.s)
                    Button("Call") { ask(job, p, engine) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .compact))
                        .disabled(job.stage == "called" || model.sending)
                        .accessibilityIdentifier("service-call")
                }
            }
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
    }

    private func history(_ p: CityServiceProvider) -> String {
        if p.done > 0 { return "Done \(p.done.countText("job")) for you" }
        return p.total > 0 ? "\(p.total.countText("job")) done this month" : engineTrade(p.trade)
    }

    private func engineTrade(_ trade: String) -> String { store.engine?.cityServiceTradeName(trade) ?? trade }

    private func post(_ job: CityServiceJob, _ engine: GameEngine) -> some View {
        let fee: Double = job.freeToPost ? 0 : CityServiceJobs.advertFee(market: engine.cityServiceMoney(nok: Double(job.market)))
        let posted: Bool = job.stage == "advertised"
        return Button {
            pending = PendingAction(title: "Post it on the map", 
                                    message: job.freeToPost ? "No company can do this yet, so there is no fee." : "The fee is \(engine.homeCurrency.amount(fee)). Companies send offers and you pick.",
                                    button: "Post", alwaysAsk: true) { run(.advertise(job: job.id), "Posted on the map.") }
        } label: {
            HStack(spacing: MB.Space.m) {
                CityServiceIcon(icon: .worldMap)
                VStack(alignment: .leading, spacing: 0) {
                    Text(posted ? "On the map" : "Post it on the map").mbText(.bodyStrong, color: MB.ink)
                    Text("Companies send offers, you pick. Looking takes time.").mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                if !posted {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(job.freeToPost ? "Free" : engine.homeCurrency.amount(fee)).mbText(.rowFigure, color: MB.ink)
                        Text("fee").mbText(.micro, color: MB.inkSoft)
                    }
                }
            }
            .padding(MB.Space.l)
            .mbCard(lift: .flat)
        }
        .buttonStyle(MBPressStyle())
        .disabled(posted || model.sending)
        .accessibilityIdentifier("service-post")
    }

    private func leave(_ job: CityServiceJob) -> some View {
        let loss: Int = Int((CityServicesTuning.bundled.kind(job.kind)?.conditionLoss ?? 0).rounded())
        return Button {
            pending = PendingAction(title: "Leave it", message: "The building slowly wears while nobody does the job.",
                                    button: "Leave it", alwaysAsk: true) { run(.leave(job: job.id), "Left for now.") }
        } label: {
            HStack(spacing: MB.Space.m) {
                CityServiceIcon(icon: .clock, tint: MB.caution)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Leave it").mbText(.bodyStrong, color: MB.ink)
                    Text("No cost now. Condition drops about \(loss).").mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
            }
            .padding(MB.Space.l)
            .mbCard(lift: .flat)
        }
        .buttonStyle(MBPressStyle())
        .disabled(job.stage == "left" || model.sending)
        .accessibilityIdentifier("service-leave")
    }

    private func ask(_ job: CityServiceJob, _ p: CityServiceProvider, _ engine: GameEngine) {
        pending = PendingAction(title: "Call \(p.name)", message: "You pay \(CityServiceText.money(p.market, engine)) if they say yes.",
                                button: "Call", alwaysAsk: true) {
            run(.call(job: job.id, provider: p.ownerID, company: p.company, price: p.market, own: nil), "They have been asked.")
        }
    }

    private func answer(_ offer: CityServiceOffer, _ engine: GameEngine) {
        pending = PendingAction(title: "Accept the offer", message: "You pay \(CityServiceText.money(offer.price, engine)).",
                                button: "Accept", alwaysAsk: true) { run(.answer(offer: offer.id, accept: true), "Accepted.") }
    }

    private func run(_ action: CityServiceAction, _ done: String) {
        guard let online else { return }
        Task { await model.send(action, done: done, online: online, store: store) }
    }
}

struct BuildingJobRow: View {
    var placeID: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?

    static func job(at placeID: String, among jobs: [CityServiceJob]) -> CityServiceJob? { jobs.first { $0.placeID == placeID } }

    var body: some View {
        Group {
            if let job = Self.job(at: placeID, among: CityServicesModel.shared.inbox?.jobs ?? []) {
                Button {
                    MBHaptics.play(.tick)
                    store.push(.cityServices(.job(job.id)))
                } label: {
                    PlotMoreRow(icon: .wrench, title: "\(CityServiceText.noun(job.kind).capitalized) \(CityServiceText.needs(job.kind))", detail: "Choose who does the job")
                }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("building-repair")
            }
        }
        .task(id: placeID) {
            if let online { await CityServicesModel.shared.refresh(online, store: store) }
        }
    }
}
