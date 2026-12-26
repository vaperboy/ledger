import SwiftUI
import GameCore
import Simulation

enum CityServicesRoute: Hashable, Sendable {
    case job(String)
    case company(Int)
    case offer(Int)
    case deals(Int)
    case agents(String)
    case agent(listing: String, owner: String, company: String)

    var key: String {
        switch self {
        case .job(let id): return "job.\(id)"
        case .company(let id): return "company.\(id)"
        case .offer(let id): return "offer.\(id)"
        case .deals(let id): return "deals.\(id)"
        case .agents(let listing): return "agents.\(listing)"
        case .agent(_, let owner, let company): return "agent.\(owner).\(company)"
        }
    }
}

struct CityServicesPage: View {
    var route: CityServicesRoute

    var body: some View {
        switch route {
        case .job(let id): CityJobReminderPage(jobID: id)
        case .company(let id): CityJobsNearbyPage(companyID: id)
        case .offer(let id): CityNewOfferPage(companyID: id)
        case .deals(let id): CityDealsPage(companyID: id)
        case .agents(let listing): CityAgentListPage(listingID: listing)
        case .agent(let listing, let owner, let company): CityAgentProfilePage(listingID: listing, ownerID: owner, companyKey: company)
        }
    }
}

enum CityServiceText {
    static func noun(_ kind: String?) -> String {
        switch kind {
        case "burstPipe": return "pipe"
        case "deadLights": return "lights"
        case "brokenLift": return "lift"
        case "dirtyOffice": return "office"
        case "brokenDoor": return "door"
        case "alarm": return "alarm"
        default: return "building"
        }
    }

    static func photo(_ kind: String?) -> String? {
        switch kind {
        case "brokenLift": return "equipment.hotel.lift"
        case "alarm": return "equipment.alarm"
        default: return nil
        }
    }

    static func needs(_ kind: String?) -> String { kind == "deadLights" ? "need service" : "needs service" }

    static func street(_ address: String) -> String {
        let words = address.split(separator: " ").filter { !$0.contains(where: \.isNumber) }
        return words.isEmpty ? address : words.joined(separator: " ")
    }

    static func left(_ hours: Int) -> String { RealTimeWords.wait(Double(hours) * 3_600) }

    static func money(_ nok: Int, _ engine: GameEngine) -> String { engine.homeCurrency.amount(engine.cityServiceMoney(nok: Double(nok))) }

    static func lowest(_ market: Int) -> Int { Int((Double(market) * 0.85).rounded(.up)) }

    static func highest(_ market: Int, percent: Int = 115) -> Int { Int((Double(market) * Double(percent) / 100).rounded(.down)) }
}

struct CityServiceScreen<Content: View>: View {
    var title: String
    var subtitle: String = ""
    var identifier: String
    @ViewBuilder var content: () -> Content
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?

    var body: some View {
        MBScroll(lazy: false) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if CityServicesModel.shared.unavailable {
                    CityServiceNote(text: OnlineError.notAvailableLine)
                } else if online?.isSignedIn != true {
                    MBEmptyState(drawing: .emptyProjects, title: "Jobs and offers from other players show here. Sign in to see them.", actionTitle: nil, action: nil)
                        .accessibilityIdentifier("service-signed-out")
                    if online != nil { SignInButtons() }
                } else {
                    if CityServicesModel.shared.inbox == nil, let problem = CityServicesModel.shared.problem { CityServiceNote(text: problem) }
                    content()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.page)
        }
        .mbScreen(title: title, subtitle: subtitle)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
        .task { if let online { await CityServicesModel.shared.refresh(online, store: store) } }
    }
}

struct CityServiceNote: View {
    var text: String

    var body: some View {
        Text(text).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CityServiceHeading: View {
    var title: String
    var trailing: String = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).mbText(.cardTitle, color: MB.ink)
            Spacer(minLength: MB.Space.s)
            Text(trailing).mbText(.caption, color: MB.inkSoft)
        }
        .accessibilityElement(children: .combine)
    }
}

struct CityServiceFigure: View {
    var value: String
    var label: String
    var tint: Color = MB.ink
    var clock: ClockMark? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.xxs) {
                if let clock { ClockMarkView(mark: clock) }
                Text(value).mbText(.cardFigure, color: tint).lineLimit(1).minimumScaleFactor(0.7)
            }
            Text(label).mbText(.micro, color: MB.inkSoft).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct CityServiceIcon: View {
    var icon: MBIcon
    var tint: Color = MB.brass

    var body: some View {
        MBIconView(icon, size: MB.Icon.m, color: tint)
            .frame(width: 36, height: 36)
            .background(Circle().fill(MBInk(MB.well)))
    }
}

struct CityServiceTradeArt: View {
    var trade: String
    var side: CGFloat = 40

    var body: some View {
        MBArt(EmpireArt.trade(trade), contentMode: .fit)
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct CityServicePriceStepper: View {
    @Binding var price: Int
    var range: ClosedRange<Int>
    var text: String
    var caption: String

    var body: some View {
        VStack(spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.m) {
                button(.minus, -50, "Lower the price", "service-price-down")
                VStack(spacing: 0) {
                    Text(text).mbText(.displayFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
                    Text(caption).mbText(.micro, color: MB.inkSoft)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                button(.plus, 50, "Raise the price", "service-price-up")
            }
        }
    }

    private func button(_ icon: MBIcon, _ step: Int, _ label: String, _ id: String) -> some View {
        Button {
            MBHaptics.play(.step)
            price = min(max(price + step, range.lowerBound), range.upperBound)
        } label: {
            MBIconView(icon, size: MB.Icon.m, color: MB.ink)
                .frame(width: MB.Space.touch, height: MB.Space.touch)
                .background(Circle().fill(MBInk(MB.well)))
                .contentShape(Circle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}
