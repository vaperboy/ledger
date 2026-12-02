import SwiftUI
import GameCore
import Simulation

struct CabinetView: View {
    private let session = StoreSession.shared
    @Environment(GameStore.self) var store
    @ObservedObject private var season = SeasonModel.shared
    @State private var detail: ArtifactItem?
    @State private var summary: CabinetSummary?

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter, alignment: .top), count: 3)

    var body: some View {
        let cabinet: Cabinet = session.state.cabinet
        MBScroll {
            if let summary {
                content(summary)
            }
        }
        .mbScreen(title: "Cabinet", subtitle: "\(cabinet.items.count) pieces", accent: PhoneApp.profile.mbAccent)
        .task { await session.load() }
        .task(id: cabinet.items.count) {
            summary = CabinetSummary.make(session.state.cabinet, claimed: season.pass.owned)
        }
        .onDisappear { CabinetSeen.markSeen(summary?.pieces.map { $0.id } ?? []) }
        .mbSheet(item: $detail, title: { _ in "" }, detent: .fit) { (item: ArtifactItem) in ArtifactDetailCard(item: item, onDone: { detail = nil }) }
    }

    @ViewBuilder private func content(_ s: CabinetSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            Text("Your pieces").mbText(.cardTitle, color: MB.ink)
            if s.pieces.isEmpty {
                MBEmptyState(drawing: .glyph(.emptyCabinet), title: "Pieces from boxes, the Season Pass and auctions stand here.",
                             actionTitle: "Open the Store", action: { store.selectTab(.custom) })
                    .accessibilityIdentifier("empty-cabinet")
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
            } else {
                LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                    ForEach(s.pieces) { (p: CabinetSummary.PieceNiche) in
                        Button { MBHaptics.play(.tick); detail = p.item } label: {
                            NicheCell(picture: p.card.map { NicheCell.Picture.card($0) } ?? .piece(p.item), name: p.name, plate: p.plate,
                                      rarity: p.rarity, isNew: p.isNew, locked: false)
                        }
                        .buttonStyle(MBPressStyle())
                        .accessibilityIdentifier("artifact-" + p.item.id)
                    }
                }
                .accessibilityIdentifier("artifact-storage")
            }
            Text("Collections").mbText(.cardTitle, color: MB.ink).padding(.top, MB.Space.s)
            LazyVStack(spacing: MB.Space.gutter) {
                ForEach(s.collections) { (c: CabinetSummary.CollectionSummary) in CollectionCard(summary: c) }
            }
        }
    }
}

struct ArtifactDetailCard: View {
    var item: ArtifactItem
    var onDone: () -> Void
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var season = SeasonModel.shared
    @ObservedObject private var local = ProfileLocal.shared
    private let session = StoreSession.shared
    @State private var desk = PieceDesk()
    @State private var mode: Mode = .info
    @State private var friends: [PlayerProfile] = []
    @State private var pending: PendingAction?
    @State private var problem: String?
    @State private var problemTone: Color = MB.loss

    enum Mode { case info, gift, company }

    var body: some View {
        let def: ArtifactDef? = ArtifactCatalog.def(item.defID)
        let card: CardDef? = CardCatalog.def(forItem: item.id)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            switch mode {
            case .info: info(def, card).transition(.move(edge: .leading).combined(with: .opacity))
            case .gift: giftList.transition(.move(edge: .trailing).combined(with: .opacity))
            case .company: companyList.transition(.move(edge: .trailing).combined(with: .opacity))
            }
            if let problem { Text(problem).mbText(.caption, color: problemTone) }
        }
        .animation(MBMotion.enter, value: mode)
        .mbConfirm($pending)
        .mbSheetTitle(card?.name ?? def?.name ?? "Artifact")
        .mbSheetFooter { footer(card) }
    }

    @ViewBuilder private func info(_ def: ArtifactDef?, _ card: CardDef?) -> some View {
        let rarity: MBRarity? = (def?.rarity ?? card?.rarity).map { MBRarity($0) }
        VStack(spacing: MB.Space.m) {
            ZStack {
                if let card { CardFace(def: card, radius: MB.Radius.control, live: true).frame(width: 140, height: 140 * 0.62) }
                else if let def { ItemArt(artifact: def, size: 96) }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 120)
            .mbWell(radius: MB.Radius.well)
            HStack(spacing: MB.Space.s) {
                if let rarity { MBPill(text: String(describing: rarity).capitalized) }
                Text(ArtifactCatalog.label(item)).mbText(.micro, color: MB.brass).monospacedDigit()
                if item.isFirstOwner { MBStatusPill(text: "First owner", state: .live) }
                Spacer(minLength: 0)
            }
            if let note = def?.note, !note.isEmpty {
                Text(note).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            PieceActions(item: item, desk: desk).environment(\.popupClose, { onDone() })
        }
    }

    @ViewBuilder private func footer(_ card: CardDef?) -> some View {
        if mode == .info {
            useButtons(card)
            if !item.isBound {
                Button { MBHaptics.play(.tick); mode = .gift; Task { await loadFriends() } } label: { Text("Gift to a friend").frame(maxWidth: .infinity) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("artifact-gift")
            }
        } else {
            Button { mode = .info; problem = nil } label: { Text("Back").frame(maxWidth: .infinity) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
        }
    }

    @ViewBuilder private func useButtons(_ card: CardDef?) -> some View {
        if let card, card.kind == .profile {
            let on: Bool = season.pass.equipped[SeasonPass.profileCardKey] == item.id
            if on {
                MBStatusPill(text: "On your card", state: .ok)
            } else {
                Button { equipProfileCard() } label: { Text("Use on your card").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("artifact-set-active")
            }
        } else if let card, card.kind == .company {
            Button { MBHaptics.play(.tick); mode = .company } label: { Text("Use for a company").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("artifact-use-company")
        } else {
            let at: Int? = local.showcase.firstIndex(of: item.id)
            Button { toggleShowcase() } label: { Text(at == nil ? "Show on your card" : "Take off your card").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("artifact-showcase")
        }
    }

    private func equipProfileCard() {
        season.equipProfileCardAsking(item.id, pending: $pending)
        if season.pass.equipped[SeasonPass.profileCardKey] == item.id { MBHaptics.play(.press) }
    }

    private func toggleShowcase() {
        var list: [String] = local.showcase
        if let i = list.firstIndex(of: item.id) { list.remove(at: i); problem = nil }
        else if list.count < ProfileLocal.showcaseSlots { list.append(item.id); problem = nil }
        else {
            MBHaptics.play(.refuse)
            problemTone = MB.caution
            problem = "Your card shows \(ProfileLocal.showcaseSlots) pieces. Take one off first."
            return
        }
        MBHaptics.play(.select)
        local.setShowcase(list)
    }

    private var giftList: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(friends.isEmpty ? "You have no friends to send it to yet." : "Pick a friend. It leaves your storage.").mbText(.caption, color: MB.inkSoft)
            ForEach(friends) { (f: PlayerProfile) in
                Button {
                    Task {
                        problem = await GiftSender.send(item, to: f, online: online, store: store)
                        problemTone = MB.loss
                        if problem == nil { onDone() }
                    }
                } label: {
                    MBRow(title: f.displayName, leading: { MBPortrait(face: nil, name: f.displayName, mood: nil, size: .s, label: f.displayName, ring: .none) }, trailing: { EmptyView() })
                }
                .buttonStyle(MBPressStyle())
            }
        }
    }

    private var companyList: some View {
        let list: [Company] = store.engine?.state.companies.filter { (c: Company) -> Bool in c.status.isLive } ?? []
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Which company wears it?").mbText(.caption, color: MB.inkSoft)
            ForEach(list) { (c: Company) in
                Button {
                    let cabinet: Cabinet = session.state.cabinet
                    let id: String = item.id
                    _ = store.act { (e: inout GameEngine) -> Void in _ = e.applyCompanyCard(itemID: id, companyID: c.id, cabinet: cabinet) }
                    MBHaptics.play(.outcomeGood)
                    onDone()
                } label: {
                    MBRow(title: c.name, leading: { EmptyView() }, trailing: { EmptyView() })
                }
                .buttonStyle(MBPressStyle())
            }
        }
    }

    private func loadFriends() async {
        guard online.isSignedIn else { friends = []; return }
        friends = (try? await online.service.friends())?.friends ?? []
    }
}

enum LookKit {
    static func reward(_ look: [String: String], _ kind: SeasonReward.Kind) -> SeasonReward? {
        look[kind.rawValue].flatMap { SeasonRewards.item($0) }
    }

    static func tint(_ r: SeasonReward) -> UInt32 { r.colors.first ?? 0xD6B889 }

    static func deep(_ r: SeasonReward) -> UInt32 { r.colors.count > 1 ? r.colors[1] : EmblemCatalog.mix(tint(r), 0x000000, 0.7) }

    static func accent(_ look: [String: String]) -> Color? {
        reward(look, .theme).map { Color(hex: tint($0)) }
    }

    static func plate(_ r: SeasonReward) -> LinearGradient {
        LinearGradient(colors: [Color(hex: EmblemCatalog.mix(deep(r), tint(r), 0.22)), Color(hex: deep(r))], startPoint: .top, endPoint: .bottom)
    }

    static func ink(_ r: SeasonReward) -> Color { Color(hex: tint(r)) }

    static func card(_ look: [String: String], cabinet: Cabinet) -> CardDef? {
        guard let id = look[SeasonPass.profileCardKey], cabinet.contains(id), let d = CardCatalog.def(forItem: id), d.kind == .profile else { return nil }
        return d
    }

    @MainActor static func company(_ store: GameStore) -> String {
        store.engine?.state.companies.first { $0.status.isLive }?.name ?? ""
    }
}

/// A banner or backdrop picture, aspect-fill and clipped to whatever space it is given: the picture is sized to the full width and height
/// of that space, so there are never empty sides, whatever the picture's own proportions.
struct BackdropFill: View {
    var reward: SeasonReward
    var scrim: Double = 0.4

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            ZStack {
                LinearGradient(colors: [Color(hex: EmblemCatalog.mix(LookKit.tint(reward), 0x000000, 0.1)), Color(hex: LookKit.deep(reward))], startPoint: .top, endPoint: .bottom)
                picture(g.size)
                LinearGradient(colors: [Color.black.opacity(scrim), Color.black.opacity(scrim * 0.6)], startPoint: .top, endPoint: .bottom)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
    }

    @ViewBuilder private func picture(_ size: CGSize) -> some View {
        #if canImport(UIKit)
        ArtLoaded(source: ArtLibrary.catalogueSource(.backdrop, reward.id), size: CGSize(width: 430, height: 430)) { phase in
            switch phase {
            case .image(let img): img.resizable().scaledToFill().frame(width: size.width, height: size.height).clipped()
            case .loading: Color.clear.overlay { ArtPlaceholder(shape: .rounded(0)) }
            case .missing: EmptyView()
            }
        }
        #endif
    }
}

/// The same backdrop for a picture that is rendered to an image (share cards): no live size reader and no video layer, which ImageRenderer
/// cannot draw and which left only the dark gradient behind the card.
struct BackdropStill: View {
    var reward: SeasonReward
    var scrim: Double = 0.12

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: EmblemCatalog.mix(LookKit.tint(reward), 0x000000, 0.1)), Color(hex: LookKit.deep(reward))], startPoint: .top, endPoint: .bottom)
            Color.clear.overlay { picture }.clipped()
            LinearGradient(colors: [Color.black.opacity(scrim), Color.black.opacity(scrim * 0.6)], startPoint: .top, endPoint: .bottom)
        }
    }

    @ViewBuilder private var picture: some View {
        #if canImport(UIKit)
        ArtLoaded(source: ArtLibrary.catalogueSource(.backdrop, reward.id), size: CGSize(width: 430, height: 430)) { phase in
            switch phase {
            case .image(let img): img.resizable().scaledToFill()
            case .loading: Color.clear.overlay { ArtPlaceholder(shape: .rounded(0)) }
            case .missing: EmptyView()
            }
        }
        #endif
    }
}

/// The company banner behind a header bar. It fills the bar's full width and height, including the status-bar area when the caller ignores
/// the top safe area; the picture is aspect-fill and clipped, so there are never empty sides. The scrim darkens toward the bottom so the
/// title stays readable. Art spec: same as the card backdrop (4:3, 1600 x 1200 px, subject in the middle 70%), cropped to a wide strip.
struct HeaderBackdropFill: View {
    var reward: SeasonReward

    var body: some View {
        BackdropFill(reward: reward, scrim: 0.55)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension LookKit {
    static func item(_ id: String) -> SeasonReward? {
        id.isEmpty ? nil : SeasonRewards.item(id)
    }

    static func companyBackdrop(_ e: GameEngine, _ companyID: Int) -> SeasonReward? {
        item(e.companyBackdrop(companyID: companyID))
    }
}

/// The moving layer of an animated card: redraws at 20fps only while on screen.
struct CardMotion: View {
    var def: CardDef
    @State private var visible: Bool = true

    private func tone(_ i: Int) -> Color { Color(hex: def.colors[min(i, def.colors.count - 1)]) }

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !visible)) { (ctx: TimelineViewDefaultContext) in
                layer(ctx.date.timeIntervalSinceReferenceDate, geo.size)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { visible = true }
        .onDisappear { visible = false }
    }

    @ViewBuilder private func layer(_ t: Double, _ size: CGSize) -> some View {
        let w: CGFloat = size.width
        let h: CGFloat = size.height
        switch def.motion {
        case .none:
            EmptyView()
        case .shimmer:
            let p: Double = t.truncatingRemainder(dividingBy: 5) / 5
            LinearGradient(colors: [.clear, Color.white.opacity(0.24), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: w * 0.45, height: h * 2.4)
                .rotationEffect(.degrees(22))
                .offset(x: CGFloat(p * 2 - 1) * w * 0.8)
        case .drift:
            ZStack {
                Circle().fill(RadialGradient(colors: [tone(0).opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: w * 0.4))
                    .frame(width: w * 0.8, height: w * 0.8)
                    .offset(x: CGFloat(sin(t * 0.45)) * w * 0.28, y: CGFloat(cos(t * 0.35)) * h * 0.3)
                Circle().fill(RadialGradient(colors: [tone(1).opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: w * 0.4))
                    .frame(width: w * 0.8, height: w * 0.8)
                    .offset(x: CGFloat(cos(t * 0.3)) * w * 0.28, y: CGFloat(sin(t * 0.5)) * h * 0.3)
            }
        case .pulse:
            RadialGradient(colors: [tone(0).opacity(0.3 + 0.2 * sin(t * 1.1)), .clear], center: .center, startRadius: 0, endRadius: max(w, h) * 0.6)
        case .aurora:
            ZStack {
                Ellipse().fill(RadialGradient(colors: [tone(0).opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: w * 0.5))
                    .frame(width: w * 1.1, height: h * 0.7)
                    .offset(x: CGFloat(sin(t * 0.4)) * w * 0.25, y: CGFloat(cos(t * 0.3)) * h * 0.2)
                Ellipse().fill(RadialGradient(colors: [tone(1).opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: w * 0.5))
                    .frame(width: w * 1.0, height: h * 0.7)
                    .offset(x: CGFloat(cos(t * 0.35)) * w * 0.25, y: CGFloat(sin(t * 0.45)) * h * 0.2)
            }
        }
    }
}

struct CardFace: View {
    var def: CardDef
    var radius: CGFloat = Theme.Radius.card
    /// False in thumbnails, grids and lists, which show a still frame; only a large focused card animates.
    var live: Bool = true
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var lowPower: Bool = MBMotionContext.shared.lowPower

    private var rim: Double {
        switch def.rarity {
        case .common: return 0.08
        case .rare: return 0.16
        case .epic: return 0.26
        case .legendary: return 0.38
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: def.colors.map { (c: UInt32) -> Color in Color(hex: c) }, startPoint: .topLeading, endPoint: .bottomTrailing))
            if live && def.isAnimated && !reduceMotion && !lowPower { CardMotion(def: def) }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name.NSProcessInfoPowerStateDidChange)) { (_: Notification) in
            lowPower = MBMotionContext.shared.lowPower
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(rim), lineWidth: 1))
    }
}

struct CardThumb: View {
    var def: CardDef
    var width: CGFloat = 64

    var body: some View {
        ZStack {
            CardFace(def: def, radius: Theme.Radius.small, live: false)
            if !def.logo.isEmpty {
                Image(systemName: def.logo).font(.system(size: width * 0.3, weight: .semibold)).foregroundStyle(Color.white.opacity(0.92))
            }
        }
        .frame(width: width, height: width * 0.62)
        .overlay(alignment: .topTrailing) {
            if def.isAnimated { Image(systemName: "sparkles").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.white.opacity(0.9)).padding(4) }
        }
        .accessibilityHidden(true)
    }
}

/// A company as other players see it: the banner fills the whole card, the logo and name sit on a darkened lower area.
/// When the tap closures are set (company customise) the logo, the name and the banner each open their own tab, and an empty banner shows a "+".
struct CompanyCardView: View {
    var name: String
    var def: CardDef?
    var logoID: String = ""
    var backdrop: SeasonReward? = nil
    /// The trade whose picture stands in for a logo that was never chosen, as on the company's other rows.
    var tradeID: String = ""
    /// Draw for an exported image: a static backdrop instead of the live one.
    var still: Bool = false
    var onLogo: (() -> Void)? = nil
    var onName: (() -> Void)? = nil
    var onBanner: (() -> Void)? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        let editing: Bool = onBanner != nil
        VStack(spacing: 0) {
            Color.clear.frame(height: editing ? 56 : 0)
                .overlay(alignment: .topTrailing) {
                    if let onBanner, backdrop == nil, def == nil {
                        Button { MBHaptics.play(.tick); onBanner() } label: { Text("Add banner") }
                            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                            .accessibilityIdentifier("card-add-banner")
                            .padding(MB.Space.s)
                    }
                }
            HStack(spacing: Theme.Space.m) {
                tap(onLogo, label: "Logo") { logo }
                tap(onName, label: "Company name") {
                    Text(name).textStyle(.headline, tint: def == nil ? Theme.ink : Color.white).lineLimit(1)
                        .shadow(color: Color.black.opacity(0.5), radius: 4, x: 0, y: 1)
                }
                Spacer(minLength: 0)
                if let def { Text(def.rarity.title).mbText(.caption, color: MBRarity(def.rarity).color) }
            }
            .padding(Theme.Space.m)
            .frame(minHeight: 64)
        }
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                if let def { CardFace(def: def, live: !still) } else { shape.fill(Theme.inset) }
                if let backdrop { if still { BackdropStill(reward: backdrop, scrim: 0.12) } else { BackdropFill(reward: backdrop, scrim: 0.12) } }
                if backdrop != nil || def != nil {
                    LinearGradient(stops: [.init(color: Color.black.opacity(0), location: 0.35), .init(color: Color.black.opacity(0.7), location: 1)], startPoint: .top, endPoint: .bottom)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { if let onBanner { MBHaptics.play(.tick); onBanner() } }
        }
        .clipShape(shape)
        .accessibilityElement(children: editing ? .contain : .combine)
    }

    @ViewBuilder private var logo: some View {
        if logoID.isEmpty && !tradeID.isEmpty {
            ThumbnailView(kind: .trade, key: tradeID, size: 40, shape: .round, glyph: Glyph.group)
        } else if logoID.isEmpty {
            Image(systemName: def?.logo ?? "briefcase.fill")
                .font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.white.opacity(0.92))
                .frame(width: 40, height: 40).background(Circle().fill(Color.white.opacity(0.16)))
        } else {
            LogoBadge(logoID: logoID, size: 40)
        }
    }

    @ViewBuilder private func tap<C: View>(_ action: (() -> Void)?, label: String, @ViewBuilder content: () -> C) -> some View {
        if let action {
            Button { MBHaptics.play(.tick); action() } label: { content().frame(minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(label)
        } else {
            content()
        }
    }
}
