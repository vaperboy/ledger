import SwiftUI
import Simulation

struct LookTone: Equatable, Sendable {
    var isDark: Bool
    var scrim: Double
    var bright: LookRGB
    var low: LookRGB
    var high: LookRGB
    var floor: LookRGB
    var accent: LookRGB

    static let scrimColour = LookRGB(0x060912)
    static let white = LookRGB(0xFFFFFF)

    static let fallback = LookTone(isDark: true, scrim: 0.5, bright: LookRGB(0xFFFFFF), low: LookRGB(0x000000), high: LookRGB(0xFFFFFF),
                                   floor: LookRGB(0x0B0F18), accent: LookRGB(0xF2C14E))

    var ink: LookRGB { LookRGB(isDark ? 0xFFFFFF : 0x1B1A22) }
    var soft: LookRGB { LookRGB(isDark ? 0xC9CDD8 : 0x54525E) }
    var panelBase: LookRGB { LookRGB(isDark ? 0x0D111C : 0xFFFCFA) }
    var panelAlpha: Double { isDark ? 0.86 : 0.94 }
    var tileAlpha: Double { isDark ? 0.09 : 1 }
    var gain: LookRGB { LookRGB(isDark ? 0x7FE0A8 : 0x0E7443) }
    var loss: LookRGB { LookRGB(isDark ? 0xFF9C8F : 0xB3261E) }
    var accentInk: LookRGB { LookRGB(isDark ? 0x15131B : 0xFFFFFF) }
    var ground: LookRGB { panelBase.over(floor, alpha: panelAlpha) }
    var headlineUnder: LookRGB { Self.scrimColour.over(bright, alpha: scrim) }
    var panels: [LookRGB] { [panelBase.over(low, alpha: panelAlpha), panelBase.over(high, alpha: panelAlpha)] }
    var tiles: [LookRGB] { panels.map { (p: LookRGB) -> LookRGB in LookTone.white.over(p, alpha: tileAlpha) } }

    static let table: [String: LookTone] = load(Bundle.main.resourcePath.map { $0 + "/Content/look-tones.json" })

    static func load(_ path: String?) -> [String: LookTone] {
        guard let path, let data = FileManager.default.contents(atPath: path),
              let rows = try? JSONDecoder().decode([String: Row].self, from: data) else { return [:] }
        return rows.mapValues { (row: Row) -> LookTone in row.tone }
    }

    private struct Row: Decodable {
        var dark: Bool
        var scrim: Double
        var bright: String
        var low: String
        var high: String
        var floor: String
        var accent: String

        var tone: LookTone {
            func rgb(_ s: String) -> LookRGB { LookRGB(UInt32(s, radix: 16) ?? 0) }
            return LookTone(isDark: dark, scrim: scrim, bright: rgb(bright), low: rgb(low), high: rgb(high), floor: rgb(floor), accent: rgb(accent))
        }
    }

    static func of(_ id: String) -> LookTone { table[id] ?? table[MBSkinCatalog.defaultBackground.id] ?? fallback }
}

struct PlayerLook: Equatable, Sendable {
    var isDark: Bool
    var ink, soft, panel, tile, line, accent, accentInk, gain, loss: Color
    var ground: Color

    var scheme: ColorScheme { isDark ? .dark : .light }

    init(tone t: LookTone) {
        isDark = t.isDark
        ink = t.ink.color
        soft = t.soft.color
        panel = t.panelBase.color.opacity(t.panelAlpha)
        tile = t.isDark ? Color.white.opacity(t.tileAlpha) : Color.white
        line = t.ink.color.opacity(t.isDark ? 0.14 : 0.12)
        accent = t.accent.color
        accentInk = t.accentInk.color
        gain = t.gain.color
        loss = t.loss.color
        ground = t.ground.color
    }

    @MainActor static func equippedBackgroundID() -> String {
        MBSkinCatalog.background(SeasonModel.shared.pass.equipped[SeasonReward.Kind.screenBackground.rawValue]).id
    }

    @MainActor static func current(_ store: GameStore) -> PlayerLook { forBackground(id: equippedBackgroundID()) }

    static func forBackground(id: String) -> PlayerLook { PlayerLook(tone: LookTone.of(id)) }

    func money(_ v: Double) -> Color { v > 0.5 ? gain : (v < -0.5 ? loss : soft) }
}

struct LookPanel<Content: View>: View {
    private let look: PlayerLook
    private let content: Content

    init(look: PlayerLook, @ViewBuilder content: () -> Content) {
        self.look = look
        self.content = content()
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
    }

    var body: some View {
        content
            .padding(.horizontal, MB.Space.page)
            .padding(.top, MB.Space.l)
            .padding(.bottom, MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .top)
            .foregroundStyle(look.ink)
            .environment(\.colorScheme, look.scheme)
            .background(alignment: .top) {
                shape.fill(look.panel)
                    .shadow(color: .black.opacity(0.22), radius: 12, x: 0, y: -6)
                    .padding(.bottom, -700)
            }
    }
}

struct LookBackdrop: View {
    private let backgroundID: String

    init(backgroundID: String) {
        self.backgroundID = backgroundID
    }

    var body: some View {
        let tone: LookTone = LookTone.of(backgroundID)
        GeometryReader { (g: GeometryProxy) in
            ZStack(alignment: .top) {
                MB.ground
                if let reward = SeasonRewards.item(backgroundID) {
                    BackdropPicture(reward: reward, tall: true, moving: false)
                        .frame(width: g.size.width, height: g.size.height)
                        .id(backgroundID)
                }
                scrim(tone, height: g.size.height)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func scrim(_ tone: LookTone, height: CGFloat) -> some View {
        let shade: Color = LookTone.scrimColour.color
        return LinearGradient(stops: [.init(color: shade.opacity(tone.scrim), location: 0), .init(color: shade.opacity(tone.scrim), location: 0.34),
                                      .init(color: shade.opacity(tone.scrim * 0.4), location: 0.5), .init(color: shade.opacity(0), location: 0.64)],
                              startPoint: .top, endPoint: .bottom)
            .frame(height: height)
    }
}

struct BankCardFace: View {
    private let cardID: String
    private let balance: String
    private let digits: String
    private let width: CGFloat

    static let ratio: CGFloat = 1.6

    init(cardID: String, balance: String, digits: String, width: CGFloat) {
        self.cardID = cardID
        self.balance = balance
        self.digits = digits
        self.width = width
    }

    private var scale: CGFloat { width / 350 }
    private var height: CGFloat { width / Self.ratio }
    private var full: Bool { width >= 160 }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: max(9, 16 * scale), style: .continuous) }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            picture
            if showsWords { shade }
            if full {
                MBCardChip()
                    .frame(width: 42 * scale, height: 31 * scale)
                    .padding(.leading, 20 * scale)
                    .padding(.top, 22 * scale)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            if showsWords { words }
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.3), lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 14 * scale, x: 0, y: 10 * scale)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var showsWords: Bool { full && !balance.isEmpty }

    private var shade: some View {
        LinearGradient(stops: [.init(color: LookTone.scrimColour.color.opacity(0), location: 0.3),
                               .init(color: LookTone.scrimColour.color.opacity(0.68), location: 0.62),
                               .init(color: LookTone.scrimColour.color.opacity(0.82), location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }

    private var spoken: String {
        let title: String = MBSkinCatalog.skin(cardID).title + " bank card"
        if balance.isEmpty { return title }
        return title + ", " + balance + " in the bank" + (digits.isEmpty ? "" : ", ending " + digits)
    }

    @ViewBuilder private var picture: some View {
        if let art = MBSkinCatalog.skin(cardID).art {
            ZStack {
                MBArt(art).frame(width: width, height: height).blur(radius: 8).drawingGroup().clipped()
                MBArt(art, contentMode: .fit).frame(width: width, height: height)
            }
            .frame(width: width, height: height)
        } else {
            LinearGradient(colors: [MB.bankGold1, MB.bankGold3], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private var words: some View {
        HStack(alignment: .lastTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text("In the bank").font(MBFont.fixed(size: 14 * scale, weight: 500))
                Text(balance)
                    .font(MBFont.fixed(size: 26 * scale, weight: 600))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            Spacer(minLength: MB.Space.xs)
            if !digits.isEmpty { Text(digits).font(MBFont.fixed(size: 15 * scale, weight: 600)).tracking(1) }
        }
        .foregroundStyle(Color.white)
        .shadow(color: .black.opacity(0.7), radius: 3, x: 0, y: 1)
        .padding(.horizontal, 20 * scale)
        .padding(.bottom, 15 * scale)
    }
}
