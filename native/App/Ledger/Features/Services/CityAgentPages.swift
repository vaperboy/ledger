import SwiftUI
import GameCore
import Property
import Simulation

struct CityAgentRow: View {
    var listingID: String
    var identifier = "home-sale-agent"
    @Environment(GameStore.self) private var store

    var body: some View {
        Button("Use an estate agent") { store.push(.cityServices(.agents(listingID))) }
            .buttonStyle(MBSecondaryButtonStyle(size: .large))
            .accessibilityIdentifier(identifier)
    }
}

struct HomeLetAgentRow: View {
    var buildingID: Int
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var listingID: String?

    var body: some View {
        VStack(spacing: 0) {
            if let listingID { CityAgentRow(listingID: listingID, identifier: "home-let-agent") }
        }
        .task(id: buildingID) {
            guard let online, online.isSignedIn else { return }
            let mine: [HomeRentRow] = (try? await online.service.myHomeRentals()) ?? []
            listingID = mine.first { $0.buildingID == buildingID }?.id
        }
    }
}

struct CityAgentListPage: View {
    var listingID: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var list: CityAgentList?
    @State private var loaded = false

    var body: some View {
        CityServiceScreen(title: "Estate agents", identifier: "service-agents-page") {
            if let list {
                if let mandate = list.mandate {
                    CityServiceNote(text: mandate.status == "accepted" ? "\(mandate.name ?? "An agency") is \(list.letting == true ? "letting" : "selling") this home."
                                    : "Waiting for \(mandate.name ?? "the agency") to answer.")
                }
                CityServiceNote(text: list.letting == true ? "\(CityAgentText.months(list.letMonths ?? 1)) rent, paid only when the home is let."
                                : "\(CityAgentText.percent(list.feeMille)) fee, paid only when the home is sold.")
                if list.agents.isEmpty { CityServiceNote(text: "No player runs an estate agency here yet.") }
                VStack(spacing: 0) {
                    ForEach(list.agents) { (a: CityAgentList.Agent) in
                        Button { store.push(.cityServices(.agent(listing: listingID, owner: a.ownerID, company: a.company))) } label: {
                            HStack(spacing: MB.Space.m) {
                                CityServiceTradeArt(trade: "estate")
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(a.name).mbText(.name, color: MB.ink).lineLimit(2)
                                    Text(a.deals > 0 ? "\(a.deals) homes done in this area" : "None done in this area yet").mbText(.caption, color: MB.inkSoft)
                                }
                                Spacer(minLength: MB.Space.s)
                                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                            }
                            .padding(.vertical, MB.Space.s)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("service-agent")
                        AuthorSafetyButton(author: .player(a.ownerID, a.name))
                        MBHairline()
                    }
                }
            } else {
                CityServiceNote(text: loaded ? "Estate agents are not available right now." : "Loading.")
            }
        }
        .task(id: listingID) {
            list = await CityServicesModel.shared.read(online) { try await $0.cityAgentList(listing: listingID) }
            loaded = true
        }
    }
}

enum CityAgentText {
    static func percent(_ mille: Int) -> String {
        (Double(mille) / 1000).formatted(.percent.precision(.fractionLength(0...1)))
    }

    static func months(_ count: Int) -> String { count == 1 ? "1 month" : "\(count) months" }
}

struct CityAgentProfilePage: View {
    var listingID: String
    var ownerID: String
    var companyKey: String
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @Environment(\.dismiss) private var dismiss
    @State private var agent: CityAgentProfile?
    @State private var loaded = false

    var body: some View {
        CityServiceScreen(title: agent?.name ?? "Estate agent", subtitle: agent?.city ?? "", identifier: "service-agent-page") {
            if let agent {
                page(agent)
            } else {
                CityServiceNote(text: loaded ? "This agency is not available." : "Loading.")
            }
        }
        .task(id: ownerID) {
            agent = await CityServicesModel.shared.read(online) { try await $0.cityAgentPage(listing: listingID, agent: ownerID, company: companyKey) }
            loaded = true
        }
    }

    @ViewBuilder private func page(_ agent: CityAgentProfile) -> some View {
        HStack(spacing: MB.Space.m) {
            CityServiceTradeArt(trade: "estate", side: 56)
            VStack(alignment: .leading, spacing: 0) {
                Text(agent.name).mbText(.screenTitle).lineLimit(2)
                Text(["Estate agent", agent.address].compactMap { $0 }.joined(separator: ", ")).mbText(.caption, color: MB.inkSoft)
            }
        }
        HStack(alignment: .top, spacing: MB.Space.m) {
            CityServiceFigure(value: CityAgentText.percent(agent.feeMille), label: "fee when a home is sold")
            CityServiceFigure(value: CityAgentText.months(agent.letMonths ?? 1), label: "rent, fee when let")
            CityServiceFigure(value: "\(agent.done)", label: "homes done, last 6 months")
        }
        if !agent.homes.isEmpty {
            CityServiceHeading(title: "Homes on its list", trailing: "\(agent.listed) in all")
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: MB.Space.gutter) {
                ForEach(agent.homes) { (h: CityAgentProfile.Home) in home(h) }
            }
        }
        if !agent.areas.isEmpty {
            CityServiceHeading(title: "Well known where it sells", trailing: "Last 6 months")
            let most: Int = max(agent.areas.map(\.sold).max() ?? 1, 1)
            ForEach(agent.areas) { (a: CityAgentProfile.Area) in
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    HStack {
                        Text(CityArea(rawValue: a.area)?.name() ?? "Area").mbText(.body, color: MB.ink)
                        Spacer()
                        Text("\(a.sold) sold").mbText(.rowFigure, color: MB.ink)
                    }
                    GeometryReader { (g: GeometryProxy) in
                        Capsule().fill(MB.well).overlay(alignment: .leading) {
                            Capsule().fill(MB.brass).frame(width: g.size.width * CGFloat(a.sold) / CGFloat(most))
                        }
                    }
                    .frame(height: 6)
                }
                .accessibilityElement(children: .combine)
            }
        }
        Button(agent.letting == true ? "Ask them to let my home" : "Ask them to sell my home") { ask(agent) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .disabled(CityServicesModel.shared.sending)
            .accessibilityIdentifier("service-agent-ask")
    }

    private func home(_ h: CityAgentProfile.Home) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            MBArtCover(key: .file("home." + h.design + ".photo"))
                .frame(height: 86)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous))
                .overlay(alignment: .topLeading) {
                    Text(h.`let` == true ? "To let" : "For sale").mbText(.micro, color: MB.ink)
                        .padding(.horizontal, MB.Space.s).padding(.vertical, MB.Space.xxs)
                        .background(Capsule().fill(MB.cardTop))
                        .padding(MB.Space.xs)
                }
            Text("\(h.price.formatted(.number.precision(.fractionLength(0)))) \(h.currency)\(h.`let` == true ? " a month" : "")").mbText(.rowFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7)
            Text(h.title).mbText(.micro, color: MB.inkSoft).lineLimit(2)
        }
        .accessibilityElement(children: .combine)
    }

    private func ask(_ agent: CityAgentProfile) {
        guard let online else { return }
        Task {
            if await CityServicesModel.shared.send(.askAgent(listing: listingID, agent: ownerID, company: companyKey),
                                                  done: "\(agent.name) has been asked.", online: online, store: store) {
                dismiss()
            }
        }
    }
}
