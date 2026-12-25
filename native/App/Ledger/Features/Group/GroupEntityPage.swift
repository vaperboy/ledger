import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation
import Events

struct EntityOverviewSummary: ScreenSummary {
    var place: String
    var picture: MBArtKey
    var crest: MBArtKey
    var ownership: Double
    var profit: Double
    var revenue: Double
    var staff: Int
    var isOpen: Bool
    var openText: String
    var franchised: Int
    var waiting: Int
    var question: String
    var currency: Currency

    var state: String {
        let first: String = franchised > 0 ? "\(openText) \u{00B7} \(franchised) franchised out" : openText
        return "\(first) \u{00B7} Sales \(currency.compact(revenue)) in the last 30 days"
    }

    func yourPart(of value: Double) -> Double { value * ownership / 100 }

    static func asking(_ d: ManagerModel.BoardDecision) -> String {
        guard d.kind == "space" || d.kind == "eq", let name = d.advisor.split(separator: " ").first else { return d.title }
        return name.trimmingCharacters(in: .punctuationCharacters) + " wants to " + d.title.prefix(1).lowercased() + d.title.dropFirst()
    }

    @MainActor static func make(_ e: GameEngine, entity: GroupEntity) -> EntityOverviewSummary {
        let cos: [Company] = entity.members.compactMap { (id: Int) -> Company? in e.state.company(id) }.filter { (c: Company) -> Bool in c.status.isLive }
        var staff: Int = 0
        var open: Int = 0
        var franchised: Int = 0
        var revenue: Double = 0
        var profit: Double = 0
        for c in cos {
            staff += e.state.staff(of: c).count + (c.managerID != nil ? 1 : 0)
            if c.status == .open { open += 1 }
            if e.isFranchisor(companyID: c.id) { franchised += e.franchiseSystem(companyID: c.id)["units"].array.count }
            let f = e.businessResults(companyID: c.id)
            revenue += f?.lastThirtyDays.sales ?? 0
            profit += f?.lastThirtyDays.estimatedProfit ?? 0
        }
        let openText: String = open > 0 ? "Open" : "Closed"
        let key: String? = e.boardKey(companyID: entity.companyID)
        let waiting: Int = key.map { (k: String) -> Int in e.boardOpenDecisions(key: k) } ?? 0
        let raised: [ManagerModel.BoardDecision] = key.map { (k: String) -> [ManagerModel.BoardDecision] in e.boardDecisionList(key: k) } ?? []
        let first: ManagerModel.BoardDecision? = raised.first { (d: ManagerModel.BoardDecision) -> Bool in d.recommends } ?? raised.first
        var place: String = entity.kind
        var picture: MBArtKey = .file("premises.none-small.1")
        var crest: MBArtKey = .file("premises.none-small.1")
        var ownership: Double = 0
        if let co = e.state.company(entity.companyID) {
            let trade = e.tradeInfo(companyID: co.id)
            let premises = e.state.premises(of: co)
            let kind: String? = premises.kind ?? trade?.premisesKind
            let size: Double = premises.squareMetres > 0 ? premises.squareMetres : (trade?.premisesM2 ?? 0)
            picture = TradeArt.hero(tradeID: co.type, premisesKind: kind, squareMetres: size, companyID: co.id)
            crest = EmpireArt.company(co.id, in: e)
            ownership = co.ownership
            place = "\(e.tradeName(co)) in \(e.cityName(co))"
            if !co.value("franchise").isNull { place = "Franchise \u{00B7} " + place }
            let places: Int = e.state.locationCount(ofBusiness: co.id)
            if places > 1 { place += " \u{00B7} \(places) locations" }
        }
        return EntityOverviewSummary(place: place, picture: picture, crest: crest, ownership: ownership, profit: profit, revenue: revenue,
                                     staff: staff, isOpen: open > 0, openText: openText, franchised: franchised, waiting: waiting,
                                     question: first.map { (d: ManagerModel.BoardDecision) -> String in asking(d) } ?? "", currency: e.homeCurrency)
    }
}

struct GroupFigure: Equatable, Identifiable {
    var value: String
    var label: String
    var tint: Color = MB.ink
    var id: String { label }
}

struct GroupFigureRow: View {
    var figures: [GroupFigure]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
                                                         : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.m))
        layout {
            ForEach(figures) { (f: GroupFigure) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(f.value).mbText(.cardFigure, color: f.tint).lineLimit(1).minimumScaleFactor(0.6)
                    Text(f.label).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct GroupEntityPage: View {
    @Environment(GameStore.self) var store
    var entity: GroupEntity
    @Binding var section: GroupSection
    @Binding var grow: Bool

    var body: some View {
        let sum: EntityOverviewSummary? = store.summary("entityOverview." + entity.id) { (e: GameEngine) -> EntityOverviewSummary in
            EntityOverviewSummary.make(e, entity: entity)
        }
        LookPage(title: "") {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                if let e = store.engine, let sum {
                    if section == .overview {
                        GroupEntityPicture(backdropID: e.companyBackdrop(companyID: entity.companyID), tradeID: e.state.company(entity.companyID)?.type ?? "",
                                           place: .company(entity.companyID))
                    }
                    identity(sum, e)
                    MBSegmented(selection: $section, items: GroupSection.allCases, title: { (s: GroupSection) -> String in s == .board && sum.waiting > 0 ? "\(s.rawValue) \u{00B7} \(sum.waiting)" : s.rawValue }, style: .tabs,
                                label: "Company sections", identifier: { (s: GroupSection) -> String in "group-tab-" + s.rawValue })
                    content(e, section, sum)
                }
            }
        }
    }

    private func identity(_ sum: EntityOverviewSummary, _ e: GameEngine) -> some View {
        let style: (theme: String, badge: String) = e.companyStyle(companyID: entity.companyID)
        return HStack(spacing: MB.Space.m) {
            LogoTile(logoID: e.companyLogoID(companyID: entity.companyID), tradeID: e.state.company(entity.companyID)?.type ?? "",
                     hue: style.theme, mark: style.badge, size: 56)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(entity.name).mbText(.pageTitle, color: MB.ink).lineLimit(2).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Text(sum.place).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func content(_ e: GameEngine, _ s: GroupSection, _ sum: EntityOverviewSummary) -> some View {
        switch s {
        case .overview:
            VStack(alignment: .leading, spacing: MB.Space.gutter) {
                GroupEntityOverview(entity: entity, summary: sum)
                if sum.waiting > 0 {
                    GroupEntityQuestion(question: sum.question, waiting: sum.waiting, vote: { withAnimation(MBMotion.enter) { section = .board } })
                }
                GroupEntityActions(entity: entity, grow: $grow)
                BusinessLocationsSection(companyID: entity.companyID)
                if store.ownerSetsAuthorityInGroup && e.state.company(entity.companyID)?.managerID != nil {
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        Text("What the manager may decide").mbText(.cardTitle, color: MB.inkBright)
                        ManagerAuthorityBlock(companyID: entity.companyID)
                    }
                }
                GroupEntityManagement(engine: e, entity: entity)
            }
        case .board: GroupBoardroom(engine: e, entity: entity).padding(.top, MB.Space.s)
        case .owners: GroupEntityOwnersContent(engine: e, entity: entity)
        }
    }
}

struct GroupEntityOwnersContent: View {
    var engine: GameEngine
    var entity: GroupEntity

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            GroupEntityOwners(engine: engine, entity: entity)
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Owners and sales").mbText(.cardTitle, color: MB.inkBright)
                GroupEntityOwnership(engine: engine, entity: entity)
            }
        }
    }
}

struct GroupEntityPicture: View {
    var picture: MBArtKey? = nil
    var backdropID: String = ""
    var tradeID: String = ""
    var place: PlacePictureKey? = nil

    var body: some View {
        let look: PlayerLook = PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID())
        PlaceArtLayer(key: place) {
            if let picture { MBArt(picture) } else { CompanyBackdrop(backdropID: backdropID, tradeID: tradeID) }
        }
            .frame(maxWidth: .infinity)
            .frame(height: 220)
            .overlay(LinearGradient(colors: [look.solid.opacity(0), look.solid], startPoint: .center, endPoint: .bottom))
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous))
            .padding(.horizontal, -MB.Space.page)
            .padding(.top, -MB.Space.l)
            .accessibilityHidden(true)
    }
}

struct GroupEntityOverview: View {
    var entity: GroupEntity
    var summary: EntityOverviewSummary

    private var figures: [GroupFigure] {
        var out: [GroupFigure] = [
            GroupFigure(value: summary.currency.change(summary.profit, compact: true), label: "profit, last 30 days", tint: MB.change(summary.profit)),
            GroupFigure(value: "\(summary.staff)", label: "staff")]
        if entity.hasChange {
            let text: String = entity.changeShare.map { (s: Double) -> String in Figures.percentChange(s) } ?? summary.currency.change(entity.changeAmount, compact: true)
            out.append(GroupFigure(value: text, label: "in 30 days", tint: MB.change(entity.changeAmount)))
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .lastTextBaseline, spacing: MB.Space.m) {
                    worth
                    Spacer(minLength: MB.Space.s)
                    part(.trailing)
                }
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    worth
                    part(.leading)
                }
            }
            GroupFigureRow(figures: figures)
            Text(summary.state).mbText(.caption, color: summary.isOpen ? MB.gain : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("entity-info")
    }

    private var worth: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text("Worth").mbText(.caption, color: MB.inkSoft)
            Text(summary.currency.amount(entity.value)).mbText(.pageFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }

    private func part(_ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: MB.Space.xxs) {
            Text("Your part").mbText(.caption, color: MB.inkSoft)
            Text(summary.currency.amount(summary.yourPart(of: entity.value))).mbText(.cardFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }
}

struct GroupEntityQuestion: View {
    var question: String
    var waiting: Int
    var vote: () -> Void

    private var text: String {
        if question.isEmpty { return "\(waiting) \(waiting == 1 ? "vote waits" : "votes wait") for you" }
        return waiting > 1 ? "\(question), and \(waiting - 1) more" : question
    }

    var body: some View {
        let look: PlayerLook = PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID())
        Button {
            MBHaptics.play(.tick)
            vote()
        } label: {
            HStack(spacing: MB.Space.m) {
                Text(text).mbText(.bodyStrong, color: look.buttonInk).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                Text("Vote").mbText(.buttonS, color: look.button)
                    .padding(.horizontal, MB.Space.l)
                    .frame(minHeight: MB.Space.touch)
                    .background(Capsule().fill(look.buttonInk))
            }
            .padding(MB.Space.m)
            .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(look.button))
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityIdentifier("group-vote")
    }
}

struct GroupEntityActions: View {
    @Environment(GameStore.self) var store
    var entity: GroupEntity
    @Binding var grow: Bool

    var body: some View {
        VStack(spacing: 0) {
            MBHairline()
            Button { MBHaptics.play(.tick); store.openCompany(entity.companyID) } label: {
                MBRow(title: "Run the company", subtitle: "Team, sales, results", chevron: true,
                      leading: { MBIconView(.sun, size: MB.Icon.m, color: MB.brass) },
                      trailing: { EmptyView() })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("group-open-company")
            MBHairline()
            Button { MBHaptics.play(.tick); grow = true } label: {
                MBRow(title: "Grow", subtitle: "More places, abroad, brand", chevron: true,
                      leading: { MBIconView(.chartUp, size: MB.Icon.m, color: MB.brass) },
                      trailing: { EmptyView() })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("group-grow")
        }
    }
}

struct GroupGrowScreen: View {
    var entity: GroupEntity

    var body: some View {
        LookPage(title: "Grow", detail: entity.name) { EntityExpansionView(companyID: entity.companyID) }
    }
}

extension MBTradeHeroSummary {
    static func company(_ e: GameEngine, companyID: Int) -> MBTradeHeroSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let page: CompanyHeaderSummary = CompanyPageSummary.make(e, companyID: companyID).header
        let gauge = e.tradeGauge(companyID: companyID)
        let fraction: Double = gauge?.fraction ?? 0
        let hasData: Bool = gauge?.hasData ?? false
        let carTrade: Bool = co.type == "cardealer" || co.type == "usedcar"
        let tone: MBRingGauge.Tone
        if gauge?.status == .atCapacity || (gauge?.family == .retail && !carTrade && fraction < 0.25) {
            tone = .caution
        } else if gauge?.status == .open && hasData && fraction == 0 {
            tone = .loss
        } else {
            tone = .brass
        }
        return MBTradeHeroSummary(
            companyID: companyID, routeKey: page.routeKey, name: co.name, kindLine: e.tradeName(co) + " \u{00B7} " + e.cityName(co),
            picture: page.picture, crest: page.crest, status: page.status, statusText: page.statusText, lightsOff: page.lightsOff,
            worth: CompanySale.estimatedValue(e.state, companyID: companyID, data: e.data),
            currencyCode: e.currency(for: co).country.currencyCode,
            gaugeLabel: gauge?.label ?? "", gaugeFraction: fraction, gaugeCentre: gauge?.centre ?? "", gaugeCaption: gauge?.caption ?? "",
            gaugeTone: tone, hasGaugeData: hasData)
    }
}
