import SwiftUI
import GameCore
import Businesses
import Property
import Simulation

struct CityDealsPage: View {
    var companyID: Int
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var pending: PendingAction?
    @State private var limit: Double?

    private static let topNOK = 8000.0
    private var model: CityServicesModel { CityServicesModel.shared }

    var body: some View {
        let company: Company? = store.engine?.state.company(companyID)
        CityServiceScreen(title: "Deals", subtitle: company?.name ?? "", identifier: "service-deals-page") {
            if let company, let engine = store.engine {
                manager(company, engine)
                deals(engine)
                muted()
            }
        }
        .modifier(CompanyColours(companyID: companyID))
        .mbConfirm($pending)
    }

    @ViewBuilder private func manager(_ company: Company, _ engine: GameEngine) -> some View {
        if company.managerID == nil {
            CityServiceNote(text: "Hire a manager to let someone accept offers while you are away.")
        } else {
            let top: Double = engine.cityServiceMoney(nok: Self.topNOK)
            let held: Double = limit ?? Double(engine.cityServiceAuthority(companyID: company.id))
            let on: Bool = held > 0
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.m) {
                    let person: Person? = company.managerID.flatMap { engine.state.people[$0] }
                    if let person {
                        MBPortrait(face: person.faceKey.map { MBArtKey.face($0) }, name: person.name, mood: nil, size: .m, label: person.name, ring: .none)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Let your manager accept offers").mbText(.bodyStrong, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        Text("\(person.map { "\($0.name) says" } ?? "Says") yes for you while you are away").mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: MB.Space.s)
                    MBSwitch(isOn: Binding(get: { on }, set: { set($0 ? engine.cityServiceMoney(nok: 2500) : 0) }),
                             label: "Let your manager accept offers")
                        .accessibilityIdentifier("service-manager-switch")
                }
                if on {
                    MBHairline()
                    HStack(alignment: .firstTextBaseline) {
                        Text("Only offers under").mbText(.body, color: MB.inkSoft)
                        Spacer()
                        Text(engine.homeCurrency.amount(held)).mbText(.bigFigure, color: MB.ink)
                    }
                    MBSlider(value: Binding(get: { held }, set: { set($0) }), range: 0...max(top, held, 1), step: max(engine.cityServiceMoney(nok: 100), 1),
                             label: "Only offers under")
                    HStack {
                        Text(engine.homeCurrency.amount(0)).mbText(.micro, color: MB.inkSoft)
                        Spacer()
                        Text(engine.homeCurrency.amount(max(top, held))).mbText(.micro, color: MB.inkSoft)
                    }
                }
            }
            .padding(MB.Space.l)
            .mbCard(lift: .flat)
        }
    }

    private func set(_ amount: Double) {
        limit = amount
        store.act { (e: inout GameEngine) in e.setCityServiceAuthority(companyID: companyID, amount: amount) }
        if let online { Task { await model.refresh(online, store: store) } }
    }

    @ViewBuilder private func deals(_ engine: GameEngine) -> some View {
        let running: [CityServiceDeal] = model.more?.deals ?? []
        let weekly: Int = running.filter { !$0.mine }.reduce(0) { $0 + $1.price }
        CityServiceHeading(title: "Standing deals", trailing: running.isEmpty ? "" : "\(running.count) running, \(CityServiceText.money(weekly, engine)) a week")
        if running.isEmpty { CityServiceNote(text: "No standing deals yet.") }
        VStack(spacing: 0) {
            ForEach(running) { (d: CityServiceDeal) in
                HStack(spacing: MB.Space.m) {
                    if let trade = CityServicesTuning.bundled.kind(d.kind)?.trades.first?.trade {
                        CityServiceTradeArt(trade: trade)
                    } else {
                        CityServiceIcon(icon: .handshake)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(CityServiceReads.jobName(d.kind)), every week").mbText(.name, color: MB.ink).lineLimit(2)
                        Text("\(d.other ?? "A business"), next \(Date(timeIntervalSince1970: d.nextDue).formatted(.dateTime.weekday(.wide)))")
                            .mbText(.caption, color: MB.inkSoft).lineLimit(2)
                    }
                    Spacer(minLength: MB.Space.s)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(CityServiceText.money(d.price, engine)).mbText(.rowFigure, color: d.mine ? MB.gain : MB.ink)
                        Button("End") {
                            pending = PendingAction(title: "End the deal", message: "No more weekly jobs or payments.", button: "End",
                                                    destructive: true, alwaysAsk: true) { run(.endDeal(deal: d.id), "Deal ended.") }
                        }
                        .buttonStyle(MBQuietButtonStyle())
                        .accessibilityIdentifier("service-deal-end")
                    }
                }
                .padding(.vertical, MB.Space.s)
                MBHairline()
            }
        }
        CityServiceNote(text: "A deal pays every 7 days. Either side can end it. It also ends if the money is not there.")
    }

    @ViewBuilder private func muted() -> some View {
        let held: [CityServiceMore.Muted] = model.more?.muted ?? []
        if !held.isEmpty {
            CityServiceHeading(title: "Muted")
            ForEach(held) { (m: CityServiceMore.Muted) in
                HStack(spacing: MB.Space.m) {
                    CityServiceIcon(icon: .close)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(m.name ?? "A business").mbText(.name, color: MB.ink)
                        Text("Cannot send you offers").mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer(minLength: MB.Space.s)
                    Button("Unmute") { run(.mute(from: m.fromID, company: m.company, on: false), "Unmuted.") }
                        .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                        .accessibilityIdentifier("service-unmute")
                }
            }
        }
    }

    private func run(_ action: CityServiceAction, _ done: String) {
        guard let online else { return }
        Task { await model.send(action, done: done, online: online, store: store) }
    }
}
