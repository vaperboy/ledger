import SwiftUI
import Simulation

struct LookTone: Equatable, Sendable {
    var isDark: Bool
    var scrim: Double
    var bright: LookRGB
    var low: LookRGB
    var high: LookRGB
    var floor: LookRGB
    var panelBase: LookRGB
    var panelAlpha: Double
    var tile: LookRGB
    var line: LookRGB
    var accent: LookRGB
    var second: LookRGB
    var ink: LookRGB
    var soft: LookRGB
    var gain: LookRGB
    var loss: LookRGB
    var button: LookRGB
    var buttonInk: LookRGB
    var chart: [LookRGB]

    static let shadeAmounts: [Double] = [0.3, 0.06, 0.2, 0.12]

    var shades: [LookRGB] { Self.shadeAmounts.map { (amount: Double) -> LookRGB in shade(amount) } }

    private func shade(_ amount: Double) -> LookRGB {
        let away: LookRGB = isDark ? LookRGB(0x000000) : Self.white
        var out: LookRGB = accent.over(tile, alpha: amount)
        for _ in 0..<40 where [ink, soft, gain, loss].contains(where: { (word: LookRGB) -> Bool in word.contrast(out) < 4.5 }) {
            out = away.over(out, alpha: 0.06)
        }
        return out
    }

    static let scrimColour = LookRGB(0x060912)
    static let white = LookRGB(0xFFFFFF)

    static let fallback = LookTone(isDark: true, scrim: 0.5, bright: white, low: LookRGB(0x000000), high: white, floor: LookRGB(0x0B0F18),
                                   panelBase: LookRGB(0x0D1730), panelAlpha: 0.93, tile: LookRGB(0x1A2640), line: LookRGB(0x363E53),
                                   accent: LookRGB(0xF2C14E), second: LookRGB(0x8DC4FF), ink: LookRGB(0xF0F3FC), soft: LookRGB(0xBDC7DF),
                                   gain: LookRGB(0x7FE0A8), loss: LookRGB(0xFF9C8F), button: LookRGB(0xF2C14E), buttonInk: LookRGB(0x231903),
                                   chart: [LookRGB(0xF2C14E), LookRGB(0x8DC4FF), LookRGB(0x75D7FF), LookRGB(0xBDC7DF)])

    var ground: LookRGB { panelBase.over(floor, alpha: panelAlpha) }
    var headlineUnder: LookRGB { Self.scrimColour.over(bright, alpha: scrim) }
    var panels: [LookRGB] { [panelBase.over(low, alpha: panelAlpha), panelBase.over(high, alpha: panelAlpha)] }
    var dots: [LookRGB] { [panelBase, accent, second] }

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
        var panel: String
        var alpha: Double
        var tile: String
        var line: String
        var accent: String
        var second: String
        var ink: String
        var soft: String
        var gain: String
        var loss: String
        var button: String
        var buttonInk: String
        var chart: [String]

        var tone: LookTone {
            func rgb(_ s: String) -> LookRGB { LookRGB(UInt32(s, radix: 16) ?? 0) }
            let series: [LookRGB] = chart.map { (s: String) -> LookRGB in rgb(s) }
            return LookTone(isDark: dark, scrim: scrim, bright: rgb(bright), low: rgb(low), high: rgb(high), floor: rgb(floor),
                            panelBase: rgb(panel), panelAlpha: alpha, tile: rgb(tile), line: rgb(line),
                            accent: rgb(accent), second: rgb(second), ink: rgb(ink), soft: rgb(soft),
                            gain: rgb(gain), loss: rgb(loss), button: rgb(button), buttonInk: rgb(buttonInk), chart: series)
        }
    }

    static func of(_ id: String) -> LookTone { table[id] ?? table[MBSkinCatalog.defaultBackground.id] ?? fallback }
}

struct PlayerLook: Equatable, Sendable {
    var isDark: Bool
    var ink, soft, panel, solid, tile, line, accent, second, button, buttonInk, gain, loss: Color
    var chart: [Color]
    var ground: Color

    var scheme: ColorScheme { isDark ? .dark : .light }

    init(tone t: LookTone) {
        isDark = t.isDark
        ink = t.ink.color
        soft = t.soft.color
        panel = t.panelBase.color.opacity(t.panelAlpha)
        solid = t.panelBase.color
        tile = t.tile.color
        line = t.line.color
        accent = t.accent.color
        second = t.second.color
        button = t.button.color
        buttonInk = t.buttonInk.color
        gain = t.gain.color
        loss = t.loss.color
        chart = t.chart.map { (c: LookRGB) -> Color in c.color }
        ground = t.ground.color
    }

    @MainActor static func equippedBackgroundID() -> String {
        MBSkinCatalog.background(SeasonModel.shared.pass.equipped[SeasonReward.Kind.screenBackground.rawValue]).id
    }

    @MainActor static func current(_ store: GameStore) -> PlayerLook { forBackground(id: equippedBackgroundID()) }

    static func forBackground(id: String) -> PlayerLook { PlayerLook(tone: LookTone.of(id)) }

    func money(_ v: Double) -> Color { v > 0.5 ? gain : (v < -0.5 ? loss : soft) }
}

struct LookDots: View {
    private let backgroundID: String
    private let size: CGFloat

    init(backgroundID: String, size: CGFloat = 12) {
        self.backgroundID = backgroundID
        self.size = size
    }

    var body: some View {
        let dots: [LookRGB] = LookTone.of(backgroundID).dots
        HStack(spacing: -size / 4) {
            ForEach(dots.indices, id: \.self) { (i: Int) in
                Circle()
                    .fill(dots[i].color)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.75), lineWidth: 1))
                    .frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

struct LookMiniPanel: View {
    private let backgroundID: String
    private let height: CGFloat

    init(backgroundID: String, height: CGFloat) {
        self.backgroundID = backgroundID
        self.height = height
    }

    private var unit: CGFloat { height / 112 }

    var body: some View {
        let look: PlayerLook = PlayerLook.forBackground(id: backgroundID)
        VStack(spacing: 8 * unit) {
            shortcuts(look)
            line(look)
            HStack(spacing: 6 * unit) {
                figure(look, tint: look.gain)
                figure(look, tint: look.loss)
            }
            Capsule().fill(look.button)
                .overlay(Capsule().fill(look.buttonInk).frame(width: 44 * unit, height: 3 * unit))
                .frame(height: 16 * unit)
        }
        .padding(10 * unit)
        .frame(maxWidth: .infinity)
        .frame(height: height, alignment: .top)
        .background(UnevenRoundedRectangle(topLeadingRadius: 16 * unit, topTrailingRadius: 16 * unit, style: .continuous).fill(look.panel))
        .accessibilityHidden(true)
    }

    private func shortcuts(_ look: PlayerLook) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { _ in
                Circle().fill(look.tile)
                    .overlay(Circle().fill(look.second).padding(5 * unit))
                    .frame(width: 18 * unit, height: 18 * unit)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func line(_ look: PlayerLook) -> some View {
        Path { (p: inout Path) in
            let heights: [CGFloat] = [13, 9, 11, 6, 8, 3, 5, 0]
            for (i, y) in heights.enumerated() {
                let point = CGPoint(x: CGFloat(i) * 13 * unit, y: y * unit)
                if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
        }
        .stroke(look.chart.first ?? look.accent, style: StrokeStyle(lineWidth: max(1.5, 2 * unit), lineCap: .round, lineJoin: .round))
        .frame(width: 91 * unit, height: 13 * unit)
    }

    private func figure(_ look: PlayerLook, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4 * unit) {
            Capsule().fill(look.ink).frame(width: 22 * unit, height: 3 * unit)
            Capsule().fill(tint).frame(width: 30 * unit, height: 4 * unit)
        }
        .padding(7 * unit)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8 * unit, style: .continuous).fill(look.tile))
    }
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
            .tint(look.accent)
            .environment(\.colorScheme, look.scheme)
            .environment(\.mbPalette, MBPalette.dressed(look))
            .background(alignment: .top) {
                shape.fill(look.panel)
                    .shadow(color: .black.opacity(0.22), radius: 12, x: 0, y: -6)
                    .padding(.bottom, -700)
            }
            .preference(key: MBBarBackingKey.self, value: look.ground)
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
    private let holder: String

    static let ratio: CGFloat = 1.6

    init(cardID: String, balance: String, digits: String, width: CGFloat, holder: String = "") {
        self.cardID = cardID
        self.balance = balance
        self.digits = digits
        self.width = width
        self.holder = holder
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
            if !holder.isEmpty && width >= 88 { holderName }
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.3), lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 14 * scale, x: 0, y: 10 * scale)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var showsWords: Bool { full && !balance.isEmpty }

    private var holderName: some View {
        Text(holder)
            .font(MBFont.fixed(size: max(9, 16 * scale), weight: 600))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(Color.white)
            .shadow(color: .black.opacity(0.75), radius: 3, x: 0, y: 1)
            .frame(maxWidth: width * 0.62, alignment: .trailing)
            .padding(max(6, 16 * scale))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }

    private var shade: some View {
        LinearGradient(stops: [.init(color: LookTone.scrimColour.color.opacity(0), location: 0.3),
                               .init(color: LookTone.scrimColour.color.opacity(0.68), location: 0.62),
                               .init(color: LookTone.scrimColour.color.opacity(0.82), location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }

    private var spoken: String {
        let title: String = MBSkinCatalog.skin(cardID).title + " bank card"
        if balance.isEmpty { return holder.isEmpty ? title : title + ", " + holder }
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
