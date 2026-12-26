import SwiftUI
import Countries
import GameCore
import Businesses
import Simulation

struct MBFourPoint: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY)
        let k: CGFloat = 0.18
        p.move(to: CGPoint(x: c.x, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: c.y), control: CGPoint(x: c.x + r.width * k, y: c.y - r.height * k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: r.maxY), control: CGPoint(x: c.x + r.width * k, y: c.y + r.height * k))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: c.y), control: CGPoint(x: c.x - r.width * k, y: c.y + r.height * k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: r.minY), control: CGPoint(x: c.x - r.width * k, y: c.y - r.height * k))
        return p
    }
}

struct MBMomentRow: Identifiable {
    var title: String
    var detail: String
    var reward: Unlockable? = nil
    var icon: MBIcon? = nil
    var id: String { title + detail }
}

enum MBMomentPage {
    static func rows(_ c: MBMomentContent) -> [MBMomentRow] {
        var out: [MBMomentRow] = []
        if c.wellLeft == "Unlocks" { out += unlockRows(c) }
        if let id = c.rewardOutfit, let outfit = GoldCosmetics.cosmetic(id) {
            out.append(MBMomentRow(title: outfit.item.title, detail: "New outfit", reward: Unlockable(outfit)))
        }
        if let gold = c.rewardGold, gold > 0 {
            out.append(MBMomentRow(title: "\(gold) gold", detail: "Already added to your gold", reward: .gold(gold)))
        }
        return out
    }

    static func unlockRows(_ c: MBMomentContent) -> [MBMomentRow] {
        var out: [MBMomentRow] = []
        if case .level(let level) = c.figure {
            out += FeatureUnlocks.unlocks(atLevel: level).map { (r: FeatureUnlocks.Row) -> MBMomentRow in
                MBMomentRow(title: r.title, detail: r.gives.prefix(1).uppercased() + r.gives.dropFirst(), icon: icon(r.feature))
            }
            out += LevelRewards.skins(at: level).map { MBMomentRow(title: LevelRewards.skinName($0), detail: "A new look", reward: Unlockable($0)) }
            out += LevelRewards.cards(at: level).map { (d: CardDef) -> MBMomentRow in
                MBMomentRow(title: d.name, detail: d.kind == .profile ? "A new look for your player card" : "A new look for one of your companies", reward: .card(d))
            }
        }
        if out.isEmpty {
            out = c.wellRight.components(separatedBy: ", ").filter { !$0.isEmpty }.map { MBMomentRow(title: $0, detail: "Now open") }
            if let card = c.perLine { out.append(MBMomentRow(title: card, detail: "A new card")) }
        }
        return out
    }

    static func icon(_ feature: LevelFeature) -> MBIcon {
        switch feature {
        case .store: return .store
        case .rankings: return .trophy
        case .group: return .group
        case .rivals: return .team
        case .abroad: return .globe
        case .jointVentures: return .personPlus
        case .luxury: return .diamond
        case .newCompany, .chain: return .plus
        case .bigTrades: return .crown
        default: return .flag
        }
    }

    static func showsLine(_ c: MBMomentContent) -> Bool { c.wellLeft != "Unlocks" && !(c.wellLeft.isEmpty && c.wellRight.isEmpty) }
}

struct MBMomentStage: View {
    @Environment(MBEventCenter.self) private var center

    var body: some View {
        if let event = center.stage, event.level == .moment {
            MBMomentScene(event: event).id(event.id)
        }
    }
}

private struct MBMomentScene: View {
    let event: MBEvent

    @Environment(GameStore.self) private var store
    @Environment(MBEventCenter.self) private var center
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @AccessibilityFocusState private var titleFocused: Bool

    @State private var dateText = ""
    @State private var shown = false
    @State private var exiting = false
    @State private var page = 0

    private var content: MBMomentContent {
        event.moment ?? MBMomentContent.plain(event, date: dateText)
    }

    private var cardPages: [MBMomentContent] {
        let c = content
        if !c.pages.isEmpty { return c.pages }
        if c.figure == .none && c.leftName.isEmpty && !c.closingList.isEmpty { return [] }
        return [c]
    }

    private var totalPages: Int { cardPages.count + (content.closingList.isEmpty ? 0 : 1) }
    private var onClosing: Bool { page >= cardPages.count }
    private var current: MBMomentContent { onClosing ? content : cardPages[page] }
    private var closingTitle: String { event.row == .alsoToday ? "Also today" : "Also won" }
    private var currency: Currency { store.engine?.homeCurrency ?? MBSample.currency }

    private var rightCrest: MBArtKey? {
        if case .crestPair(_, let right)? = event.lead { return right }
        return nil
    }

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            ZStack(alignment: .top) {
                Rectangle().fill(MBInk(MB.groundDeep))
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: MB.Space.m) {
                            if onClosing {
                                closing
                            } else {
                                top(width: geo.size.width, height: geo.size.height * 0.36)
                                details
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, MB.Space.l)
                    }
                    .scrollIndicators(.hidden)
                    .id(page)
                    Button { advance() } label: { Text("Continue").frame(maxWidth: .infinity) }
                        .buttonStyle(MBPrimaryButtonStyle(size: .large))
                        .accessibilityIdentifier("moment-continue")
                        .padding(.horizontal, MB.Space.page)
                        .padding(.bottom, MB.Space.xxl)
                        .padding(.top, MB.Space.s)
                }
            }
        }
        .ignoresSafeArea()
        .opacity(shown && !exiting ? 1 : 0)
        .animation(reduceMotion ? MBMotion.fade : MBMotion.reveal, value: shown)
        .animation(MBMotion.exit, value: exiting)
        .contentShape(Rectangle())
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { finish() }
        .onAppear { start() }
    }

    @ViewBuilder private func top(width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            if let id = event.painting {
                MBArtCover(key: .painting(id), alignment: .top)
                    .frame(width: width, height: height)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                    .accessibilityHidden(true)
            } else {
                Color.clear.frame(width: width, height: height)
            }
            switch event.row {
            case .newRank?:
                HalfBodyAvatar(look: ProfileLocal.shared.avatar, width: width * 0.62, mood: .proud)
                    .frame(height: height, alignment: .bottom)
                    .clipped()
                    .accessibilityHidden(true)
            case .levelUp?:
                AvatarHead(look: ProfileLocal.shared.avatar, size: 150)
                    .overlay(Circle().strokeBorder(MB.gain, lineWidth: 4))
                    .accessibilityHidden(true)
            default:
                EmptyView()
            }
        }
        .frame(width: width, height: height)
    }

    private var details: some View {
        VStack(spacing: MB.Space.m) {
            Text((current.tag.isEmpty ? content.tag : current.tag).uppercased()).mbText(.overline, color: MB.inkSoft)
                .multilineTextAlignment(.center)
            Text(current.headline.isEmpty ? content.headline : current.headline)
                .mbText(.momentTitle, color: MB.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
            parties
            if current.figure != .none {
                VStack(spacing: MB.Space.xxs) {
                    Text(current.figureLabel).mbText(.caption, color: MB.inkSoft)
                    figure
                    if let line = current.perLine, current.wellLeft != "Unlocks" {
                        Text(line).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            if !current.copy.isEmpty {
                Text(current.copy).mbText(.body, color: MB.inkSoft).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let term = current.term, !term.start.isEmpty { timeline(term) }
            else if MBMomentPage.showsLine(current) { line }
            if current.wellLeft == "Unlocks" {
                Text("Unlocks").mbText(.cardTitle, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
            }
            rows
        }
        .padding(.horizontal, MB.Space.page)
    }

    @ViewBuilder private var parties: some View {
        if let right = current.rightName {
            let layout: AnyLayout = type.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: MB.Space.m))
                : AnyLayout(HStackLayout(alignment: .top, spacing: MB.Space.s))
            layout {
                party(current.leftName, current.leftRole, crest: event.crest)
                if let seal = event.seal { MBSeal(text: seal, feel: nil, cue: nil) }
                party(right, current.rightRole ?? "", crest: rightCrest)
            }
        } else if let art = current.centerArt {
            MBArt(art, contentMode: .fit).frame(width: 96, height: 96).accessibilityHidden(true)
            if !current.leftName.isEmpty { party(current.leftName, current.leftRole, crest: nil) }
        } else if !current.leftName.isEmpty && event.row != .levelUp && event.row != .newRank {
            party(current.leftName, current.leftRole, crest: event.crest)
            if let seal = event.seal { MBSeal(text: seal, feel: nil, cue: nil) }
        }
    }

    private func party(_ name: String, _ role: String, crest: MBArtKey?) -> some View {
        VStack(spacing: MB.Space.xxs) {
            if let crest { CompanyCrest(art: crest, size: .s78, label: name) }
            Text(name).mbText(.name, color: MB.ink).multilineTextAlignment(.center).lineLimit(2)
            if !role.isEmpty { Text(role).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var figure: some View {
        Group {
            switch current.figure {
            case .money(let v, _): MBRollingFigure(value: v, format: { currency.amount($0) }, start: .zero, duration: MBMotion.long, feedback: false)
            case .rank(let n): Text("No. \(n)")
            case .count(let n, let unit): Text("\(n) \(unit)")
            case .level(let n): Text("\(n)")
            case .words(let w): Text(w)
            case .none: EmptyView()
            }
        }
        .mbText(.displayFigure, color: MB.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }

    private var line: some View {
        VStack(spacing: MB.Space.xs) {
            if let term = current.term { MBTermCapsules(total: term.total, done: term.done) }
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(current.wellLeft).mbText(.caption, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                Text(current.wellRight).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func timeline(_ term: MBMomentContent.Term) -> some View {
        VStack(spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.s) {
                dot
                rule
                Text(Figures.counted(term.total, "month", "months")).mbText(.name, color: MB.ink).fixedSize()
                rule
                dot
            }
            HStack(alignment: .top, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Starts").mbText(.caption, color: MB.inkSoft)
                    Text(term.start).mbText(.bodyStrong, color: MB.ink)
                }
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("Ends").mbText(.caption, color: MB.inkSoft)
                    Text(term.end).mbText(.bodyStrong, color: MB.ink)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Figures.counted(term.total, "month", "months") + ", from " + term.start + " to " + term.end)
    }

    private var dot: some View { Circle().strokeBorder(MB.gain, lineWidth: 2).frame(width: 10, height: 10) }
    private var rule: some View { Capsule().fill(MB.gain).frame(height: 2) }

    private var rows: some View {
        let list: [MBMomentRow] = MBMomentPage.rows(current)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(list) { (row: MBMomentRow) in
                if row.id != list.first?.id { MBHairline() }
                HStack(spacing: MB.Space.m) {
                    if let reward = row.reward {
                        RewardThumb(item: reward, size: MB.Space.touch, opensPreview: false)
                    } else {
                        MBIconView(row.icon ?? .check, size: MB.Icon.m, color: MB.gain).frame(width: MB.Space.touch, height: MB.Space.touch)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(row.title).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                        Text(row.detail).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, MB.Space.s)
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("level-up-reward")
    }

    private var closing: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(closingTitle).mbText(.momentTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
            ForEach(Array(content.closingList.enumerated()), id: \.offset) { (p: (offset: Int, element: String)) in
                if p.offset > 0 { MBHairline() }
                HStack(spacing: MB.Space.m) {
                    MBIconView(.check, size: MB.Icon.m, color: MB.gain)
                    Text(p.element).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, MB.Space.s)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.xxl * 2)
    }

    private func start() {
        dateText = store.engine.map { GameCalendar.dateString(week: $0.state.week) } ?? ""
        titleFocused = true
        shown = true
        let c = current
        Task { @MainActor in
            MBHaptics.play(.momentRise)
            MBSound.play(.momentRise)
            await MBMotion.sleep(reduceMotion ? 0.15 : 0.6)
            MBHaptics.play(c.landFeel)
            if let cue = c.landSounds.first { MBSound.play(cue) }
        }
    }

    private func advance() {
        guard !exiting else { return }
        if page < totalPages - 1 {
            MBHaptics.play(.tick)
            withAnimation(MBMotion.enter) { page += 1 }
        } else {
            finish()
        }
    }

    private func finish() {
        guard !exiting else { return }
        exiting = true
        let id = event.id
        Task { @MainActor in
            await MBMotion.sleep(0.25)
            center.resolve(id)
        }
    }
}
