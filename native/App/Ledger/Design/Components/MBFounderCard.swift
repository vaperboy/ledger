import SwiftUI
import Countries
import Finance
import GameCore
import Simulation

enum FounderBackdrop: Equatable {
    case picture(SeasonReward)
    case card(CardDef)

    static func == (a: FounderBackdrop, b: FounderBackdrop) -> Bool {
        switch (a, b) {
        case (.picture(let x), .picture(let y)): return x.id == y.id
        case (.card(let x), .card(let y)): return x.id == y.id
        default: return false
        }
    }

    init?(worn: [String: String]) {
        if let r = LookKit.item(worn["backdrop"] ?? "") { self = .picture(r); return }
        if let d = worn["profileCard"].flatMap({ (id: String) -> CardDef? in CardCatalog.def(forItem: id) }) { self = .card(d); return }
        return nil
    }
}

struct MBFounderCard: View {
    struct Summary: Equatable {
        var name: String
        var look: AvatarLook?
        var flag: String
        var country: String
        var tradeLine: String
        var founderSince: String
        var netWorth: Double?
        var currencyCode: String?
        var level: Int?
        var trophies: [String]
    }

    enum Stage: Equatable { case blank, filling, signed, stamped, live }

    var summary: Summary
    var stage: Stage
    var backdrop: FounderBackdrop? = nil
    var flair: SeasonReward? = nil
    var badges: [String] = []
    var badgeTexts: [String] = []
    var supporter = false
    var foundersEdition = false
    var hallOfFame = false
    var strip: [Unlockable] = []
    var levelProgress: Double = 1
    var onName: (() -> Void)? = nil

    @Environment(\.mbMotion) private var motion
    @State private var ring = 0.0
    @State private var nameProgress = 1.0
    @State private var drawn = 0.0
    @State private var sealOn = false
    @State private var currency: Currency?

    private var rank: Int {
        switch stage {
        case .blank: return 0
        case .filling: return 1
        case .signed: return 2
        case .stamped: return 3
        case .live: return 4
        }
    }

    private var spoken: String {
        var line = (foundersEdition ? "Player card, Founder's Edition. " : "Player card. ") + "\(summary.name), \(summary.country), \(summary.tradeLine)."
        if let flair { line += " Flair: \(flair.title)." }
        if stage == .live {
            if let level = summary.level { line += ", level \(level)" }
            if let worth = summary.netWorth, let currency { line += ", net worth \(currency.display(worth))" }
        }
        return line
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Color.clear.mbGlassCard()
                if let backdrop { backdropLayer(backdrop) }
                Guilloche().drawingGroup()
                HStack(alignment: .top, spacing: MB.Space.l) {
                    portrait
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        field(summary.name.isEmpty ? nil : summary.name, width: geo.size.width * 0.42, height: 22) {
                            HStack(spacing: MB.Space.xs) {
                                nameLabel
                                if let flair { FlairMark(reward: flair, size: 30).accessibilityIdentifier("card-flair") }
                            }
                        }
                        if hasBadges { badgeRow }
                        field(summary.country.isEmpty ? nil : summary.country, width: geo.size.width * 0.34, height: 14) {
                            Text("\(summary.flag) \(summary.country)").mbText(.caption, color: MB.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        }
                        field(summary.tradeLine.isEmpty ? nil : summary.tradeLine, width: geo.size.width * 0.4, height: 14) {
                            Text(summary.tradeLine).mbText(.caption, color: MB.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        }
                        Text("Founder since \(summary.founderSince)").mbText(.micro, color: MB.inkFaint).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(MB.Space.l)
                if stage == .live { liveStrip.frame(maxHeight: .infinity, alignment: .bottom).padding(MB.Space.l) }
                if rank >= 2 {
                    SignaturePath()
                        .trim(from: 0, to: motion.reduceMotion ? 1 : drawn)
                        .stroke(MB.brassHi, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                        .opacity(motion.reduceMotion ? drawn : 1)
                        .frame(width: 220 * geo.size.width / 300, height: 28 * geo.size.width / 300)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(MB.Space.l)
                }
                MBIconView(.ledgerMark, size: 22, color: MB.brass.opacity(0.4))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(MB.Space.l)
                if rank >= 3 && foundersEdition {
                    MBSeal(text: "Founder")
                        .mbSealLand(sealOn)
                        .onAppear { sealOn = true }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(14)
                }
            }
        }
        .aspectRatio(1.586, contentMode: .fit)
        .clipShape(shape)
        .accessibilityElement(children: onName == nil ? .ignore : .contain)
        .accessibilityLabel(spoken)
        .task(id: summary.currencyCode) { currency = Self.currency(for: summary.currencyCode) }
        .onChange(of: summary.name) { old, new in setName(old: old, new: new) }
        .onChange(of: stage, initial: true) { old, new in stageChanged(old: old, new: new) }
        .onChange(of: levelProgress, initial: true) { _, new in
            withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.resolved(.gauge)) { ring = new }
        }
    }

    @ViewBuilder private func backdropLayer(_ b: FounderBackdrop) -> some View {
        ZStack {
            switch b {
            case .picture(let r): BackdropFill(reward: r, scrim: 0)
            case .card(let d): CardFace(def: d, radius: 0, live: stage == .live)
            }
            LinearGradient(stops: [.init(color: MB.shadowInk.opacity(0.62), location: 0), .init(color: MB.shadowInk.opacity(0.28), location: 0.55),
                                   .init(color: .clear, location: 0.85)], startPoint: .leading, endPoint: .trailing)
            LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: MB.shadowInk.opacity(0.55), location: 1)], startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
    }

    private var hasBadges: Bool { hallOfFame || supporter || !badges.isEmpty || !badgeTexts.isEmpty }

    private var badgeRow: some View {
        ViewThatFits(in: .horizontal) {
            badgeLine(pills: 2)
            badgeLine(pills: 1)
            badgeLine(pills: 0)
        }
        .frame(minHeight: 36, alignment: .leading)
    }

    private func badgeLine(pills: Int) -> some View {
        HStack(spacing: 0) {
            if hallOfFame { HallOfFameMark() }
            ForEach(badges, id: \.self) { (id: String) in
                if let b = ProfileBadge(rawValue: id) { ProfileBadgeMark(badge: b) }
            }
            if supporter { SupporterMark() }
            ForEach(badgeTexts.prefix(pills), id: \.self) { (t: String) in MBPill(text: t, direction: .flat).padding(.leading, MB.Space.xs) }
        }
    }

    @ViewBuilder private var nameLabel: some View {
        let text = Text(summary.name).mbText(.screenTitle).lineLimit(1).mbLetterSet(nameProgress)
        if let onName {
            Button { MBHaptics.play(.tick); onName() } label: { text.frame(minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel(summary.name + ", rename")
                .accessibilityIdentifier("rename-" + summary.name)
        } else {
            text
        }
    }

    private var portrait: some View {
        Group {
            if let look = summary.look {
                AvatarHead(look: look, size: 96)
                    .clipShape(Circle())
                    .overlay { if summary.level != nil { levelRing } }
                    .id(look)
                    .transition(.opacity)
            } else {
                Circle().strokeBorder(MB.hair, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
        .frame(width: 96, height: 96)
        .animation(MBMotion.timed(.easeInOut, 0.15), value: summary.look)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.name.isEmpty ? "Your portrait" : "Portrait of \(summary.name)")
    }

    private var levelRing: some View {
        ZStack {
            Circle().strokeBorder(MB.brassHi.opacity(0.16), lineWidth: MB.Stroke.rim)
            Circle().inset(by: MB.Stroke.rim / 2)
                .trim(from: 0, to: ring)
                .stroke(MB.brassHi, style: StrokeStyle(lineWidth: MB.Stroke.rim, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }

    private func field<V: View>(_ value: String?, width: CGFloat, height: CGFloat, @ViewBuilder _ filled: () -> V) -> some View {
        ZStack(alignment: .leading) {
            if value != nil {
                filled().transition(.opacity.combined(with: .offset(y: motion.reduceMotion ? 0 : 8)))
            } else {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(MB.hair, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .frame(width: width, height: height)
            }
        }
        .animation(MBMotion.enter, value: value == nil)
    }

    private var liveStrip: some View {
        HStack(spacing: MB.Space.s) {
            if let worth = summary.netWorth, let currency { MBMoney(amount: worth, currency: currency, role: .cardFigure).fixedSize() }
            if let level = summary.level { Text("Level \(level)").mbText(.caption, color: MB.brass).fixedSize() }
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                shelf(6)
                shelf(4)
                shelf(2)
                Color.clear.frame(width: 0, height: 0)
            }
        }
    }

    @ViewBuilder private func shelf(_ count: Int) -> some View {
        if strip.isEmpty {
            HStack(spacing: MB.Space.s) {
                ForEach(Array(summary.trophies.prefix(count).enumerated()), id: \.offset) { _, art in
                    MBArt(.file(art))
                        .frame(width: 28, height: 28)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
                }
            }
        } else {
            goldStrip(count)
        }
    }

    private func goldStrip(_ count: Int) -> some View {
        HStack(spacing: MB.Space.xs) {
            ForEach(0..<count, id: \.self) { (i: Int) in
                if i < strip.count {
                    RewardThumb(item: strip[i], size: 28, opensPreview: false)
                        .clipShape(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).stroke(MB.hairFaint, lineWidth: 1).frame(width: 28, height: 28)
                }
            }
        }
        .padding(MB.Space.xs)
        .overlay(Capsule().strokeBorder(MB.brassEdge, lineWidth: 1))
        .accessibilityHidden(true)
    }

    private func setName(old: String, new: String) {
        if motion.reduceMotion || new.isEmpty { nameProgress = 1; return }
        let start = new.hasPrefix(old) && !old.isEmpty ? Double(old.count) / Double(new.count) : 0
        nameProgress = start
        withAnimation(MBMotion.timed(.linear, min(0.72, 0.03 * Double(new.count - Int(start * Double(new.count)))))) { nameProgress = 1 }
    }

    private func stageChanged(old: Stage, new: Stage) {
        guard new == .signed || new == .stamped || new == .live else { return }
        if old == .signed || old == .stamped || old == .live || drawn >= 1 { return }
        if new == .signed { MBSound.play(.signature) }
        withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.draw) { drawn = 1 }
    }

    private static func currency(for code: String?) -> Currency? {
        guard let code, let all = try? CountryBook.bundled().countries,
              let c = all.first(where: { $0.currencyCode == code }) else { return nil }
        return Currency(country: c, rates: ExchangeRates())
    }
}

private struct Guilloche: View {
    var body: some View {
        Canvas { ctx, size in
            for i in 1...24 {
                let k = CGFloat(i) / 24
                let rect = CGRect(x: size.width * (1 - k) / 2, y: size.height * (1 - k) / 2, width: size.width * k, height: size.height * k)
                ctx.stroke(Path(ellipseIn: rect), with: .color(MB.brass.opacity(0.06)), lineWidth: 0.6)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct SignaturePath: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 220
        let sy = rect.height / 28
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var path = Path()
        path.move(to: p(0, 20))
        path.addCurve(to: p(80, 14), control1: p(30, 2), control2: p(50, 30))
        path.addCurve(to: p(160, 18), control1: p(110, -2), control2: p(130, 4))
        path.addCurve(to: p(220, 10), control1: p(190, 32), control2: p(200, 26))
        return path
    }
}
