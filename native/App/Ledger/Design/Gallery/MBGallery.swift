import SwiftUI
import UIKit
import Countries

enum GalleryPage: String {
    case colour, type, surfaces, components, haptics, sounds, paintings
}

struct MBGalleryPage: View {
    let page: GalleryPage

    init(_ page: GalleryPage) { self.page = page }

    var body: some View {
        switch page {
        case .colour: GalleryColourPage()
        case .type: GalleryTypePage()
        case .surfaces: GallerySurfacesPage()
        case .components: GalleryComponentsPage()
        case .haptics: GalleryHapticsPage()
        case .sounds: GallerySoundsPage()
        case .paintings: GalleryPaintingsPage()
        }
    }
}

private struct GalleryToken: Identifiable {
    let name: String
    let color: Color
    let hex: String
    var id: String { name }
}

private func token(_ name: String, _ hex: UInt32, _ alpha: Double = 1) -> GalleryToken {
    let code: String = String(format: "%06X", hex)
    let hexText: String = alpha < 1 ? "#\(code) @\(Int((alpha * 100).rounded()))%" : "#\(code)"
    return GalleryToken(name: name, color: Color(hex: hex, opacity: alpha), hex: hexText)
}

private enum GalleryTokens {
    static let groundAndCards: [GalleryToken] = [
        token("MB.ground", 0x0B0D12), token("MB.groundDeep", 0x080A0E), token("MB.groundGlow", 0xD6B889),
        token("MB.cardTop", 0x181A1F), token("MB.cardBottom", 0x181A1F), token("MB.cardFill", 0xFFFFFF, 0.07),
        token("MB.cardHair", 0xFFFFFF, 0.08), token("MB.cardTopLight", 0xFFFFFF, 0.14), token("MB.well", 0xFFFFFF, 0.04),
        token("MB.glassFill", 0xFFFFFF, 0.08), token("MB.glassFillStrong", 0x28241F, 0.38), token("MB.chromeTop", 0x1E1A16, 0.80),
        token("MB.pillTop", 0xFFFFFF, 0.08), token("MB.onGoldTop", 0x221C13), token("MB.glassTop", 0x0C0E13, 0.90),
        token("MB.pictureShade", 0x110F0D, 0.55), token("MB.statusPillFill", 0x0E0C0A, 0.78), token("MB.scrim", 0x000000, 0.60),
        token("MB.scrimNight", 0x05060A, 0.45),
    ]

    static let edges: [GalleryToken] = [
        token("MB.hair", 0xF6EAD4, 0.10), token("MB.hairFaint", 0xF6EAD4, 0.09), token("MB.hairStrong", 0xF6EAD4, 0.14),
        token("MB.gridLine", 0xF6EAD4, 0.085), token("MB.edgeHi", 0xFFFFFF, 0.22), token("MB.edgeMid", 0xFFFFFF, 0.04),
        token("MB.edgeLow", 0xFFFFFF, 0.08), token("MB.brassEdgeHi", 0xF0D49A, 0.55), token("MB.brassEdgeMid", 0xF0D49A, 0.10),
        token("MB.brassEdgeLow", 0xF0D49A, 0.28),
    ]

    static let inks: [GalleryToken] = [
        token("MB.ink", 0xF3F0E9), token("MB.inkBright", 0xF8F5EE), token("MB.inkSoft", 0xF3F0E9, 0.62),
        token("MB.inkFaint", 0xF3F0E9, 0.50), token("MB.inkOnPicture", 0xF8F0E0, 0.86),
    ]

    static let brass: [GalleryToken] = [
        token("MB.brass", 0xD6B889), token("MB.brassHi", 0xF0D49A), token("MB.brassLo", 0x9B7B49),
        token("MB.brassPale", 0xF6E2B2), token("MB.brassSpark", 0xFFF1CC), token("MB.brassLine", 0xE9CE98),
        token("MB.brassInk", 0x1A1308), token("MB.brassWash", 0xD6B889, 0.07), token("MB.brassWashEdge", 0xD6B889, 0.30),
        token("MB.selectedEdge", 0xD6B889, 0.55), token("MB.buttonTint", 0xD6B889, 0.10), token("MB.buttonTintSoft", 0xD6B889, 0.06),
        token("MB.bankGold1", 0x8A6A2B), token("MB.bankGold2", 0x6E5222), token("MB.bankGold3", 0x3E2D10),
        token("MB.bankSpecular", 0xFFF1CC, 0.38), token("MB.sheen", 0xFFFFFF, 0.30),
    ]

    static let meaning: [GalleryToken] = [
        token("MB.gain", 0x5AD79B), token("MB.gainInk", 0x06281A), token("MB.loss", 0xF28D7C), token("MB.lossInk", 0x2B0B06),
        token("MB.caution", 0xF3B562), token("MB.cautionInk", 0x2A1903), token("MB.info", 0x8DB7F0), token("MB.infoInk", 0x07182C),
    ]

    static let glows: [GalleryToken] = [
        token("MB.glowAction", 0xF0D49A, 0.30), token("MB.glowEdge", 0xF0D49A, 0.34), token("MB.glowHot", 0xF0D49A, 0.55),
    ]

    static let alarm: [GalleryToken] = [
        token("MB.alarm", 0xE5463A), token("MB.alarmHi", 0xFF7A68), token("MB.alarmLo", 0x7A1810),
        token("MB.alarmGround", 0x120605), token("MB.alarmInk", 0xFFE9E4), token("MB.alarmGlow", 0xE5463A, 0.40),
    ]

    static let apps: [GalleryToken] = [
        token("bank", 0xD6B889), token("stats", 0x8FB3D9), token("atlas", 0x5E9BEA), token("market", 0x7AC8E0),
        token("luxury", 0xE8B9A0), token("marketplace", 0x3DBDB4), token("auctions", 0xE0935A), token("airStay", 0xF0647A),
        token("techPro", 0xC6F04D), token("store", 0xF0D49A), token("competition", 0xC98A6B), token("rankings", 0xF2CF63),
        token("world", 0x86A9DA), token("inbox", 0xE0A878), token("news", 0xEDE6D6), token("desk", 0xD6B889),
        token("profile", 0xD6B889), token("season", 0xD6B889), token("settings", 0xA8A39A), token("admin", 0xF2B84B),
    ]

    static let rooms: [(name: String, accent: MBAccent)] = [
        ("civic", .civic), ("pledge", .pledge), ("ballot", .ballot), ("oval", .oval),
        ("shadow", .shadow), ("docket", .docket), ("passport", .passport),
    ]
}

private struct GallerySwatch: View {
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous)
            .fill(color)
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous).stroke(MB.hair, lineWidth: MB.Stroke.hair))
            .frame(width: 36, height: 36)
    }
}

private struct GalleryTokenRow: View {
    let title: String
    let subtitle: String
    let color: Color

    var body: some View {
        MBRow(title: title, subtitle: subtitle, leading: { GallerySwatch(color: color) }, trailing: { EmptyView() })
    }
}

private struct GalleryHeading: View {
    let text: String

    var body: some View {
        Text(verbatim: text).mbText(.overline)
    }
}

private struct GalleryColourPage: View {
    @State private var phase: MBDayPhase = .day

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            GalleryHeading(text: "Ground and cards")
            ForEach(GalleryTokens.groundAndCards) { (t: GalleryToken) in GalleryTokenRow(title: t.name, subtitle: t.hex, color: t.color) }
            GalleryHeading(text: "Hairlines, edges and inks")
            ForEach(GalleryTokens.edges + GalleryTokens.inks) { (t: GalleryToken) in GalleryTokenRow(title: t.name, subtitle: t.hex, color: t.color) }
            GalleryHeading(text: "Brass family")
            ForEach(GalleryTokens.brass) { (t: GalleryToken) in GalleryTokenRow(title: t.name, subtitle: t.hex, color: t.color) }
            GalleryHeading(text: "Meaning and glow")
            ForEach(GalleryTokens.meaning + GalleryTokens.glows) { (t: GalleryToken) in GalleryTokenRow(title: t.name, subtitle: t.hex, color: t.color) }
            GalleryHeading(text: "Rarity: colour and vivid")
            ForEach(MBRarity.allCases, id: \.self) { (rarity: MBRarity) in
                MBRow(title: "\(rarity)", subtitle: "Colour and vivid", leading: { GallerySwatch(color: rarity.color) }, trailing: { GallerySwatch(color: rarity.vivid) })
            }
            GalleryHeading(text: "Alarm palette")
            ForEach(GalleryTokens.alarm) { (t: GalleryToken) in GalleryTokenRow(title: t.name, subtitle: t.hex, color: t.color) }
            GalleryHeading(text: "App accents")
            ForEach(GalleryTokens.apps) { (t: GalleryToken) in GalleryTokenRow(title: t.name, subtitle: t.hex, color: t.color) }
            GalleryHeading(text: "Room accents")
            ForEach(GalleryTokens.rooms, id: \.name) { (room: (name: String, accent: MBAccent)) in
                GalleryTokenRow(title: room.name, subtitle: "Room accent", color: room.accent.color)
            }
            GalleryHeading(text: "Day phase")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: MB.Space.s) {
                    ForEach(MBDayPhase.allCases, id: \.self) { (p: MBDayPhase) in
                        MBChip(title: "\(p)", isSelected: phase == p) { phase = p }
                    }
                }
            }
            ZStack {
                MBGround(phase: phase)
                Text(verbatim: "Sample card").mbText(.cardTitle)
            }
            .frame(height: 200)
            .mbCard()
        }
    }
}

private struct GalleryTypePage: View {
    private let figureRoles: [MBTextRole] = [.displayFigure, .heroFigure, .bigFigure, .cardFigure, .rowFigure, .smallFigure]

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ForEach(MBTextRole.allCases, id: \.self) { (role: MBTextRole) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(verbatim: "Net worth 16,307,103").mbText(role)
                    Text(verbatim: "\(role) \(Int(role.size)) pt weight \(NumberStyle.home.number(Double(role.weight), decimals: 2))").mbText(.caption)
                }
            }
            Text(verbatim: "1111111").mbText(.heroFigure)
            Text(verbatim: "8888888").mbText(.heroFigure)
            ForEach(figureRoles, id: \.self) { (role: MBTextRole) in
                MBMoney(amount: 16_307_103, currency: MBSample.currency, role: role)
                MBMoney(amount: -717, currency: MBSample.currency, role: role, kind: .change)
            }
        }
    }
}

private struct GallerySurfacesPage: View {
    private let lifts: [MBLift] = [.flat, .card, .chrome, .action, .stage]

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text(verbatim: "mbCard").mbText(.caption).padding(MB.Space.l).frame(maxWidth: .infinity, alignment: .leading).mbCard()
            Text(verbatim: "mbFeatureCard").mbText(.caption).padding(MB.Space.l).frame(maxWidth: .infinity, alignment: .leading).mbFeatureCard()
            Text(verbatim: "mbGlassCard gold").mbText(.caption).padding(MB.Space.l).frame(maxWidth: .infinity, alignment: .leading).mbGlassCard(edge: .gold)
            Text(verbatim: "mbGlassCard alarm").mbText(.caption).padding(MB.Space.l).frame(maxWidth: .infinity, alignment: .leading).mbGlassCard(edge: .alarm)
            Text(verbatim: "mbWell").mbText(.caption).padding(MB.Space.l).frame(maxWidth: .infinity, alignment: .leading).mbWell()
            ForEach(lifts, id: \.self) { (lift: MBLift) in
                Text(verbatim: "MBLift \(lift)").mbText(.caption).padding(MB.Space.l).frame(maxWidth: .infinity, alignment: .leading).mbCard(lift: lift)
            }
            ZStack {
                MBGround(phase: .day)
                MBRays()
                MBGoldDust(layer: .far)
                MBGoldDust(layer: .front)
            }
            .frame(height: 200)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        }
    }
}

private struct GalleryComponentsPage: View {
    @State private var seg = 0
    @State private var slide = 4.0
    @State private var fieldText = ""
    @State private var chip = 0
    @State private var chartToken = UUID()

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            section("gallery-comp-buttons", "Buttons") {
                Button("Primary large") {}.buttonStyle(MBPrimaryButtonStyle(size: .large)).accessibilityIdentifier("gallery-primary-large")
                Button("Primary regular") {}.buttonStyle(MBPrimaryButtonStyle(size: .regular))
                Button("Primary disabled") {}.buttonStyle(MBPrimaryButtonStyle(size: .regular)).disabled(true)
                Button("Primary loading") {}.buttonStyle(MBPrimaryButtonStyle(size: .regular)).environment(\.mbButtonLoading, true)
                Button("Secondary") {}.buttonStyle(MBSecondaryButtonStyle(size: .regular))
                Button("Secondary disabled") {}.buttonStyle(MBSecondaryButtonStyle(size: .regular)).disabled(true)
                Button("Negative") {}.buttonStyle(MBNegativeButtonStyle(size: .regular))
                Button("Negative disabled") {}.buttonStyle(MBNegativeButtonStyle(size: .regular)).disabled(true)
                Button("Postpone") {}.buttonStyle(MBPostponeButtonStyle(size: .regular))
                Button("Postpone disabled") {}.buttonStyle(MBPostponeButtonStyle(size: .regular)).disabled(true)
                Button("Neutral") {}.buttonStyle(MBQuietButtonStyle())
                Button("Neutral disabled") {}.buttonStyle(MBQuietButtonStyle()).disabled(true)
                Button("Neutral loading") {}.buttonStyle(MBQuietButtonStyle()).environment(\.mbButtonLoading, true)
                MBHoldButton(title: "Hold to buy", doneTitle: "Bought") {}.accessibilityIdentifier("gallery-hold-gold")
            }
            section("gallery-comp-chips", "Chips and pills") {
                HStack {
                    MBChip(title: "Chip", isSelected: chip == 0) { chip = 0 }
                    MBChip(title: "Icon chip", icon: .home, isSelected: chip == 1) { chip = 1 }
                }
                HStack {
                    MBPill(text: "+3%", direction: .up)
                    MBPill(text: "-717", direction: .down)
                    MBPill(text: "flat", direction: .flat)
                }
            }
            section("gallery-comp-header", "Seals") {
                HStack {
                    MBSeal(text: "Sealed")
                    MBSeal(text: "Alarm", tone: .alarm)
                }
            }
            section("gallery-comp-controls", "Controls") {
                MBSegmented(selection: $seg, items: [0, 1, 2], title: { ["One", "Two", "Three"][$0] }, label: "Choice", identifier: { "gallery-seg-\($0)" })
                MBSegmented(selection: $seg, items: [0, 1, 2], title: { ["One", "Two", "Three"][$0] }, style: .range, label: "Range")
                MBSlider(value: $slide, range: 0...10, step: 1, marks: [MBSliderMark(value: 5, label: "Cost")], label: "Price")
                MBField(text: $fieldText, prefix: "£", isAmount: true)
            }
            section("gallery-comp-people", "People and pictures") {
                MBBankCard(summary: MBSample.bankCard(amount: 16_307_103), style: .net, size: .home)
                MBBankCard(summary: MBSample.bankCard(amount: 5_284_300), style: .group, size: .group)
                MBBankCard(summary: MBSample.bankCard(amount: 1_284_300_550), style: .bank, size: .bank)
                MBRow(title: "Team member", subtitle: "Hired", leading: {
                    MBArt(.avatarHead(lookHash: MBSample.look.hashValue)).frame(width: 44, height: 44).clipShape(Circle())
                }, trailing: { EmptyView() })
                HStack {
                    ForEach(MBSample.faces, id: \.self) { (face: String) in
                        MBArt(.face(face)).frame(width: 44, height: 44).clipShape(Circle())
                    }
                    ForEach(MBSample.trades, id: \.self) { (trade: String) in
                        MBArt(.file(trade)).frame(width: 44, height: 44)
                    }
                    MBArt(MBSample.logo).frame(width: 44, height: 44)
                }
            }
            section("gallery-comp-charts", "Charts") {
                MBGlowChart(points: MBSample.chart, range: .month, labels: MBSample.chart.indices.map { (i: Int) -> String in "\(i + 1)" },
                            valueLabels: MBSample.chart.map { (v: Double) -> String in "\(Int(v))" })
                    .id(chartToken)
                    .frame(height: 180)
                Button("Replay chart") { chartToken = UUID() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("gallery-replay-chart")
                MBSparkline(points: MBSample.week.compactMap { $0 })
            }
            section("gallery-comp-states", "States") {
                HStack {
                    MBStatusPill(text: "On track", state: .ok)
                    MBStatusPill(text: "Tight", state: .tight)
                    MBStatusPill(text: "Short", state: .bad)
                }
                HStack {
                    MBStatusPill(text: "Closed", state: .closed)
                    MBStatusPill(text: "Live", state: .live)
                }
            }
            section("gallery-company", "Company") {
                ForEach(MBSample.heroFamilies, id: \.self) { (family: String) in
                    MBTradeHero(summary: MBSample.tradeHero(family))
                        .accessibilityIdentifier("gallery-company-hero-" + family)
                }
                MBTradeHero(summary: MBSample.tradeHeroClosed)
                    .accessibilityIdentifier("gallery-company-hero-closed")
                MBTradeHero(summary: MBSample.tradeHero("venue"), style: .strip)
                    .accessibilityIdentifier("gallery-company-hero-strip")
                MBObjectCard(picture: .cell(sheet: "items", cell: "van_box"), name: "Box van", detail: "3 on the road",
                             gauge: MBObjectGauge(value: 0.62, label: "Wear", tone: .brass), statusText: "Ready", statusState: .ok)
                    .frame(width: 180)
                    .accessibilityIdentifier("gallery-company-object-rest")
                MBObjectCard(picture: .cell(sheet: "items", cell: "van_box"), name: "Box van", detail: "3 on the road",
                             gauge: MBObjectGauge(value: 0.62, label: "Wear", tone: .caution), statusText: "Needs service", statusState: .tight,
                             phase: .needsService)
                    .frame(width: 180)
                    .accessibilityIdentifier("gallery-company-object-needsService")
                GalleryServicingCard()
                    .frame(width: 180)
                    .accessibilityIdentifier("gallery-company-object-servicing")
                MBObjectCard(picture: .cell(sheet: "items", cell: "van_box"), name: "Box van", detail: "3 on the road",
                             gauge: MBObjectGauge(value: 0.62, label: "Wear", tone: .brass), statusText: "Ready", statusState: .ok,
                             phase: .disabled)
                    .frame(width: 180)
                    .accessibilityIdentifier("gallery-company-object-disabled")
                MBObjectCard(picture: nil, name: "Box van", detail: "3 on the road", gauge: nil, statusText: nil, statusState: nil, phase: .loading)
                    .frame(width: 180)
                    .accessibilityIdentifier("gallery-company-object-loading")
            }
            section("gallery-comp-icons", "Icons") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: MB.Space.m) {
                    ForEach(MBIcon.allCases, id: \.self) { (icon: MBIcon) in
                        VStack(spacing: MB.Space.xxs) {
                            MBIconView(icon, size: MB.Icon.m, color: MB.brass)
                            Text(verbatim: icon.rawValue).mbText(.micro)
                        }
                    }
                }
            }
        }
    }

    private func section<Content: View>(_ id: String, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(verbatim: title).mbText(.overline).accessibilityIdentifier(id)
            content()
        }
    }
}

private struct GalleryServicingCard: View {
    @State private var phase: MBObjectCard.Phase = .needsService

    var body: some View {
        MBObjectCard(
            picture: .cell(sheet: "items", cell: "van_box"), name: "Box van", detail: "3 on the road",
            gauge: MBObjectGauge(value: 0.62, label: "Wear", tone: phase == .rest ? .gain : .caution),
            statusText: phase == .rest ? "Serviced" : "Needs service", statusState: phase == .rest ? .ok : .tight,
            phase: phase, action: { if phase == .needsService { phase = .servicing } })
            .task(id: phase) {
                guard phase == .servicing else { return }
                await MBMotion.sleep(MBMotion.speed > 0 ? 0.7 / MBMotion.speed : 0.7)
                phase = .rest
            }
    }
}

private struct GalleryReview: View {
    let key: String
    var noteKey: String? = nil
    @State private var choice: Int
    @State private var note: String

    init(key: String, noteKey: String? = nil) {
        self.key = key
        self.noteKey = noteKey
        let defaults = UserDefaults.standard
        _choice = State(initialValue: defaults.integer(forKey: key))
        _note = State(initialValue: noteKey.flatMap { defaults.string(forKey: $0) } ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBSegmented(selection: Binding(get: { choice }, set: { (value: Int) -> Void in
                choice = value
                UserDefaults.standard.set(value, forKey: key)
            }), items: [0, 1, 2], title: { ["Not felt", "Approved", "Redo"][$0] }, style: .range, label: "Verdict")
            if choice == 2, let noteKey {
                MBField(text: Binding(get: { note }, set: { (text: String) -> Void in
                    note = text
                    UserDefaults.standard.set(text, forKey: noteKey)
                }))
            }
        }
    }

    static func state(_ key: String) -> String {
        ["unset", "approved", "redo"][min(2, max(0, UserDefaults.standard.integer(forKey: key)))]
    }
}

private enum GalleryNames {
    static func feel(_ feel: MBFeel) -> String {
        String("\(feel)".prefix { (c: Character) -> Bool in c != "(" })
    }

    static func firesWhen(_ feel: MBFeel) -> String {
        switch feel {
        case .tick: "A small control is released: chip, round button, stepper button, card press, quiet button, a board seat voting"
        case .select: "A selection changes: tab, segmented thumb, switch, range"
        case .press: "A secondary button is released"
        case .pressMain: "A primary (lit) button is released"
        case .holdClimb: "While an MBHoldButton is held (stopped when released)"
        case .holdLand: "The hold completes"
        case .holdCancel: "The hold is released early"
        case .detent: "A slider crosses a mark (cost, market price), a drag-dismiss passes its threshold"
        case .step: "A slider or stepper moves one step (at most 20 a second)"
        case .open: "A grown screen or a sheet settles"
        case .close: "A shrink lands back in its card; a sheet is dismissed"
        case .refuse: "A disabled or refused action; a locked card; an invalid field"
        case .dayTurn: "Next day (7.7)"
        case .moneyIn: "Money arrives (8.3)"
        case .moneyOut: "Money leaves"
        case .bigPayment: "A gold-edged payment card lands"
        case .cashLow: "The cash figure turns amber; played twice 0.5 s apart when it turns red"
        case .cardLand: "An event card or decision card enters the grid; the morning card settles"
        case .outcomeGood: "A decision resolves well; a goal completes"
        case .outcomeBad: "A decision resolves badly; a decision expires"
        case .personJoin: "A hire's portrait lands in the team"
        case .personLeave: "A portrait greys and slides out"
        case .sealThud: "An MBSeal lands; a receipt; a vote carried"
        case .dealLost: "A deal is lost or withdrawn"
        case .momentRise: "A moment's stage appears"
        case .figureLand: "A big roll or the underline finishes; game-over figure rests"
        case .alarm: "An alarm card lands"
        case .powerDown: "Game over, across the card sequence"
        case .rewardRise: "A reward is claimed; level up; rank; a trophy moment's badge"
        case .stamp: "A goal is stamped; servicing completes; the founder card is stamped"
        case .crack: "Something breaks: breakdown, fire, leak, ransomware card"
        case .gavel: "Law and authority events: a ruling, a fine, an investigation"
        case .rumble: "Weather and economy shocks"
        case .bell: "Market close; a listing moment's seal"
        case .boxBurst: "The lid of a box bursts; the card's face plays it for rare, epic and legendary openings"
        }
    }

    static let feels: [MBFeel] = [
        .tick, .select, .press, .pressMain, .holdClimb, .holdLand, .holdCancel, .detent, .step, .open, .close, .refuse,
        .dayTurn, .moneyIn(.m), .moneyOut(.m), .bigPayment, .cashLow, .cardLand, .outcomeGood, .outcomeBad, .personJoin,
        .personLeave, .sealThud, .dealLost, .momentRise, .figureLand, .alarm, .powerDown, .rewardRise, .stamp, .crack,
        .gavel, .rumble, .bell, .boxBurst(.epic),
    ]
}

private struct GalleryHapticsPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ForEach(GalleryNames.feels, id: \.self) { (feel: MBFeel) in
                let name: String = GalleryNames.feel(feel)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Button { MBHaptics.preview(feel) } label: {
                        MBRow(title: name, subtitle: GalleryNames.firesWhen(feel), trailing: { EmptyView() })
                    }
                    .buttonStyle(MBRowButtonStyle())
                    GalleryReview(key: "gallery.feel.\(name)")
                }
            }
        }
    }
}

private struct GallerySoundsPage: View {
    @State private var volume: Double = MBSound.volume

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ForEach(MBSoundCue.allFiles, id: \.fileName) { (cue: MBSoundCue) in
                let file: String = cue.fileName
                let missing: Bool = Bundle.main.url(forResource: file, withExtension: "caf") == nil
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Button { MBSound.preview(cue) } label: {
                        HStack {
                            MBRow(title: file, subtitle: cue.firesWhen, trailing: { EmptyView() })
                            if missing { MBStatusPill(text: "missing", state: .closed) }
                        }
                    }
                    .buttonStyle(MBRowButtonStyle())
                    GalleryReview(key: "gallery.sound.\(file)", noteKey: "gallery.soundNote.\(file)")
                }
            }
            MBSlider(value: Binding(get: { volume }, set: { (v: Double) -> Void in
                volume = v
                MBSound.volume = v
            }), range: 0...1, step: 0.05, label: "Volume")
            Button("Copy report") {
                UIPasteboard.general.string = MBSoundCue.allFiles.map { (cue: MBSoundCue) -> String in
                    let file: String = cue.fileName
                    let note: String = UserDefaults.standard.string(forKey: "gallery.soundNote.\(file)") ?? ""
                    return "\(file)\t\(GalleryReview.state("gallery.sound.\(file)"))\t\(note)"
                }.joined(separator: "\n")
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
        }
    }
}

private struct GalleryPainting: Identifiable {
    let id: String
    let shown: String
}

private struct GalleryPaintingsPage: View {
    private static let paintings: [GalleryPainting] = [
        GalleryPainting(id: "moment.founding", shown: "Behind the struck company card for the first company"),
        GalleryPainting(id: "moment.sold", shown: "Company sold"),
        GalleryPainting(id: "moment.listed", shown: "Listed on the stock exchange"),
        GalleryPainting(id: "moment.million", shown: "Net worth thresholds"),
        GalleryPainting(id: "moment.richlist", shown: "Rich list top 100 and top ten"),
        GalleryPainting(id: "moment.awards", shown: "Business awards of the year"),
        GalleryPainting(id: "moment.firstyear", shown: "Company finished its first year"),
        GalleryPainting(id: "moment.bankrupt", shown: "Company bankrupt or seized"),
        GalleryPainting(id: "moment.gameover", shown: "Game over"),
        GalleryPainting(id: "moment.exit", shown: "Startup exit"),
        GalleryPainting(id: "moment.launch", shown: "Startup founded or launched"),
        GalleryPainting(id: "moment.trophy", shown: "Trophy earned"),
        GalleryPainting(id: "moment.rank", shown: "New career rank"),
        GalleryPainting(id: "moment.contract", shown: "First contract of a career; contracts of size XL; band of deal cards"),
        GalleryPainting(id: "moment.tender", shown: "Tender won"),
        GalleryPainting(id: "moment.acquire", shown: "Bought a stake or a rival"),
        GalleryPainting(id: "moment.loan", shown: "Loan approved"),
        GalleryPainting(id: "moment.windfall", shown: "Band of big payment cards; family image for money in"),
        GalleryPainting(id: "moment.levy", shown: "Band of fines, audits and tax cards; year-end tax alarm"),
        GalleryPainting(id: "moment.fire", shown: "Fire alarm; band of fire, flood and theft cards"),
        GalleryPainting(id: "moment.cyber", shown: "Ransomware and data leak alarms"),
        GalleryPainting(id: "moment.law", shown: "Law alarms"),
        GalleryPainting(id: "moment.debt", shown: "Debt alarms"),
        GalleryPainting(id: "moment.rival", shown: "Band of the rival-opens card"),
        GalleryPainting(id: "moment.storm", shown: "Storm alarm; band of weather cards"),
        GalleryPainting(id: "moment.economy", shown: "Economy alarms"),
        GalleryPainting(id: "moment.board", shown: "Board alarms"),
        GalleryPainting(id: "moment.record", shown: "Band of streak and weekly record cards"),
        GalleryPainting(id: "moment.yearend", shown: "Cover of the annual report"),
        GalleryPainting(id: "moment.deallost", shown: "Band of deal-lost cards"),
    ]

    private let columns: [GridItem] = [GridItem(.flexible(), spacing: MB.Space.m), GridItem(.flexible(), spacing: MB.Space.m)]

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            LazyVGrid(columns: columns, spacing: MB.Space.l) {
                ForEach(Self.paintings) { (painting: GalleryPainting) in
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        MBArt(.painting(painting.id))
                            .aspectRatio(9.0 / 16.0, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                        Text(verbatim: painting.id).mbText(.micro)
                        Text(verbatim: painting.shown).mbText(.caption)
                        GalleryReview(key: "gallery.painting.\(painting.id)", noteKey: "gallery.paintingNote.\(painting.id)")
                    }
                }
            }
            Button("Copy report") {
                UIPasteboard.general.string = Self.paintings.map { (painting: GalleryPainting) -> String in
                    let note: String = UserDefaults.standard.string(forKey: "gallery.paintingNote.\(painting.id)") ?? ""
                    return "\(painting.id)\t\(GalleryReview.state("gallery.painting.\(painting.id)"))\t\(note)"
                }.joined(separator: "\n")
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
        }
    }
}
