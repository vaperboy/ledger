import SwiftUI
import GameCore
import Simulation

struct CardMotion: View {
    var def: CardDef
    @Environment(\.mbAmbient) private var ambient
    @State private var visible: Bool = true

    private func tone(_ i: Int) -> Color { MB.swatch(def.colors[min(i, def.colors.count - 1)]) }

    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !visible || !ambient.isRunning)) { (ctx: TimelineViewDefaultContext) in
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
            LinearGradient(colors: [.clear, MB.glint.opacity(0.24), .clear], startPoint: .leading, endPoint: .trailing)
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
    var radius: CGFloat = MB.Radius.card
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
            shape.fill(LinearGradient(colors: def.colors.map { (c: UInt32) -> Color in MB.swatch(c) }, startPoint: .topLeading, endPoint: .bottomTrailing))
            if live && def.isAnimated && !reduceMotion && !lowPower { CardMotion(def: def) }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name.NSProcessInfoPowerStateDidChange)) { (_: Notification) in
            lowPower = MBMotionContext.shared.lowPower
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(MB.glint.opacity(rim), lineWidth: 1))
    }
}

struct CardThumb: View {
    var def: CardDef
    var width: CGFloat = 64

    static func art(_ def: CardDef) -> ArtSource? { ArtLibrary.catalogueSource(.artifact, def.id) }

    static func stampsSymbol(_ def: CardDef) -> Bool { !def.logo.isEmpty && art(def) == nil }

    var body: some View {
        ZStack {
            CardFace(def: def, radius: MB.Radius.thumb, live: false)
            ArtImage(source: CardThumb.art(def), size: CGSize(width: width, height: width * 0.62), shape: .rounded(0)) { Color.clear }
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous))
            if CardThumb.stampsSymbol(def) {
                MBSymbolView(def.logo, size: width * 0.3, weight: .semibold).foregroundStyle(MB.glint.opacity(0.92))
            }
        }
        .frame(width: width, height: width * 0.62)
        .overlay(alignment: .topTrailing) {
            if def.isAnimated { MBSymbolView("sparkles", size: 10, weight: .semibold).foregroundStyle(MB.glint.opacity(0.9)).padding(MB.Space.xs) }
        }
        .accessibilityHidden(true)
    }
}

struct CompanyCardPortrait: View {
    var name: String
    var def: CardDef?
    var backdrop: SeasonReward? = nil

    var body: some View {
        ZStack {
            if let def { CardFace(def: def, radius: 0) } else { MB.well }
            if let backdrop { BackdropFill(reward: backdrop, scrim: 0.12) }
            MBTextScrim(edge: .bottom, fade: MB.Space.xxl)
            VStack(spacing: MB.Space.s) {
                MBSymbolView(def?.logo ?? "briefcase.fill", size: 26, weight: .semibold).foregroundStyle(MB.glint.opacity(0.92))
                    .frame(width: 60, height: 60).background(Circle().fill(MB.glint.opacity(0.16)))
                Text(name).mbText(.name, color: MB.glint).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7)
                    .mbDrop(0.5, radius: 4, y: 1)
            }
            .padding(MB.Space.s)
        }
        .mbOverPicture()
        .accessibilityElement(children: .combine)
    }
}

struct CompanyCardView: View {
    var name: String
    var def: CardDef?
    var logoID: String = ""
    var backdrop: SeasonReward? = nil
    var tradeID: String = ""
    var still: Bool = false
    var onLogo: (() -> Void)? = nil
    var onName: (() -> Void)? = nil
    var onBanner: (() -> Void)? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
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
            HStack(spacing: MB.Space.m) {
                tap(onLogo, label: "Logo") { logo }
                tap(onName, label: "Company name") {
                    Text(name).mbText(.name, color: def == nil ? MB.ink : MB.glint).lineLimit(1)
                        .mbDrop(0.5, radius: 4, y: 1)
                }
                Spacer(minLength: 0)
                if let def { Text(def.rarity.title).mbText(.caption, color: MBRarity(def.rarity).color) }
            }
            .padding(MB.Space.m)
            .frame(minHeight: 64)
        }
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                if let def { CardFace(def: def, live: !still) } else { shape.fill(MBInk(MB.well)) }
                if let backdrop { if still { BackdropStill(reward: backdrop, scrim: 0.12) } else { BackdropFill(reward: backdrop, scrim: 0.12) } }
                if backdrop != nil || def != nil {
                    MBTextScrim(edge: .bottom, fade: MB.Space.l)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { if let onBanner { MBHaptics.play(.tick); onBanner() } }
        }
        .mbOverPicture(backdrop != nil || def != nil)
        .clipShape(shape)
        .accessibilityElement(children: editing ? .contain : .combine)
    }

    @ViewBuilder private var logo: some View {
        if logoID.isEmpty && !tradeID.isEmpty {
            MBThumbnail(kind: .trade, key: tradeID, size: 40, shape: .round, glyph: MBGlyph.group)
        } else if logoID.isEmpty {
            MBSymbolView(def?.logo ?? "briefcase.fill", size: 18, weight: .semibold).foregroundStyle(MB.glint.opacity(0.92))
                .frame(width: 40, height: 40).background(Circle().fill(MB.glint.opacity(0.16)))
        } else {
            LogoBadge(logoID: logoID, size: 40)
        }
    }

    @ViewBuilder private func tap<C: View>(_ action: (() -> Void)?, label: String, @ViewBuilder content: () -> C) -> some View {
        if let action {
            Button { MBHaptics.play(.tick); action() } label: { content().frame(minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel(label)
        } else {
            content()
        }
    }
}
