import SwiftUI
import UIKit
import Countries
import GameCore
import Simulation

struct MBMomentRise {
    static let scrim = 1
    static let headline = 2
    static let card = 3
    static let crests = 4
    static let thread = 5
    static let land = 6
    static let underline = 7
    static let well = 8
    static let copy = 9

    static func beats(first: Bool, lead: Int = 0) -> [(ms: Int, phase: Int)] {
        let all: [(ms: Int, phase: Int)] = [
            (0, scrim), (150, headline), (350, card), (600, crests), (850, thread),
            (1100, land), (1800, underline), (2000, well), (2200, copy)
        ]
        return first ? all.map { (ms: $0.ms == 0 ? 0 : $0.ms + lead, phase: $0.phase) } : all.filter { $0.ms >= 350 }
    }
}

private struct MBEdgeFromTop: Shape {
    var radius: CGFloat

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - radius, y: r.minY))
        p.addArc(center: CGPoint(x: r.maxX - radius, y: r.minY + radius), radius: radius, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - radius))
        p.addArc(center: CGPoint(x: r.maxX - radius, y: r.maxY - radius), radius: radius, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX + radius, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + radius, y: r.maxY - radius), radius: radius, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + radius))
        p.addArc(center: CGPoint(x: r.minX + radius, y: r.minY + radius), radius: radius, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.addLine(to: CGPoint(x: r.midX, y: r.minY))
        return p
    }
}

private struct MBThreadCurve: Shape {
    var sag: CGFloat

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addCurve(
            to: CGPoint(x: r.maxX, y: r.minY),
            control1: CGPoint(x: r.minX + r.width * 0.3, y: r.minY + sag * 4 / 3),
            control2: CGPoint(x: r.maxX - r.width * 0.3, y: r.minY + sag * 4 / 3)
        )
        return p
    }
}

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

private struct MBMomentCount: View {
    let to: Int
    let from: Int
    let format: (Int) -> String
    @State private var value: Int

    init(to: Int, from: Int, settled: Bool, format: @escaping (Int) -> String) {
        self.to = to
        self.from = from
        self.format = format
        _value = State(initialValue: settled ? to : from)
    }

    var body: some View {
        Text(format(value))
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(value)))
            .onAppear {
                guard value != to else { return }
                withAnimation(MBMotion.count) { value = to }
            }
    }
}

struct MBMomentCard: View {
    let event: MBEvent
    let content: MBMomentContent
    let currency: Currency
    let phase: Int
    let jumping: Bool
    let settled: Bool
    let width: CGFloat

    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type

    private var layout: MBMomentLayout? { event.layout }
    private var single: Bool { layout == .trophy || layout == .threshold || layout == .rank }

    private var rightCrest: MBArtKey? {
        if case .crestPair(_, let right)? = event.lead { return right }
        return nil
    }

    private func curve(_ c: Animation) -> Animation { jumping ? MBMotion.fade : c }

    private var spokenFigure: String {
        switch content.figure {
        case .money(let v, _): return MBMoneyFormat.parts(v, currency: currency, signed: false, short: false).spoken
        case .rank(let n): return "Number \(n)"
        case .count(let n, let unit): return "\(n) \(unit)"
        case .level(let n): return "Level \(n)"
        case .words(let w): return w
        case .none: return ""
        }
    }

    private var spoken: String {
        var parts = [content.headline, content.leftName]
        if let r = content.rightName { parts.append(r) }
        parts.append(content.figureLabel)
        parts.append(spokenFigure)
        if let line = content.perLine { parts.append(line) }
        parts.append(content.wellLeft)
        parts.append(content.wellRight)
        return parts.filter { !$0.isEmpty }.joined(separator: ". ") + "."
    }

    var body: some View {
        shell
            .overlay { edgeDraw }
            .overlay(alignment: .top) { flare }
            .overlay(alignment: .top) { if !type.isAccessibilitySize { dressing } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
    }

    @ViewBuilder private var shell: some View {
        if type.isAccessibilitySize {
            flowing
                .frame(width: width)
                .mbGlassCard()
        } else {
            Color.clear
                .frame(width: width, height: content.cardHeight)
                .mbGlassCard()
        }
    }

    private var flowing: some View {
        VStack(spacing: MB.Space.m) {
            if single { centreWell.offset(y: 48) } else { crests.offset(y: 34) }
            if let seal = event.seal { MBSeal(text: seal, feel: nil, cue: nil) }
            nameColumn(content.leftName, content.leftRole)
            if let right = content.rightName { nameColumn(right, content.rightRole ?? "") }
            Text(content.figureLabel).mbText(.overline, color: MB.brass)
            figure.dynamicTypeSize(...DynamicTypeSize.accessibility1)
            if let line = content.perLine {
                Text(line).mbText(.caption, color: MB.inkSoft).fontWeight(.semibold)
            }
            rewardRow
            VStack(spacing: MB.Space.xs) {
                Text(content.wellLeft).mbText(.caption, color: MB.inkSoft)
                Text(content.wellRight).mbText(.caption, color: MB.ink)
                if let term = content.term { MBTermCapsules(total: term.total, done: term.done) }
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity)
            .mbFixedWell()
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(MB.Space.l)
    }

    private var edgeDraw: some View {
        let drawn = phase >= MBMomentRise.card ? 1.0 : 0.0
        let edge = LinearGradient(colors: [MB.brassSpark, MB.brassHi, MB.brass], startPoint: .top, endPoint: .bottom)
        return ZStack {
            MBEdgeFromTop(radius: MB.Radius.stage).trim(from: 0, to: 0.5 * drawn)
                .stroke(edge, style: StrokeStyle(lineWidth: MB.Stroke.hair, lineCap: .round))
            MBEdgeFromTop(radius: MB.Radius.stage).trim(from: 0, to: 0.5 * drawn)
                .stroke(edge, style: StrokeStyle(lineWidth: MB.Stroke.hair, lineCap: .round))
                .scaleEffect(x: -1, y: 1)
        }
        .animation(curve(MBMotion.draw), value: drawn)
        .allowsHitTesting(false)
    }

    private var flare: some View {
        Ellipse()
            .fill(MB.brassHi.opacity(0.4))
            .frame(width: 150, height: 34)
            .blur(radius: 14)
            .offset(y: -14)
            .opacity(phase >= MBMomentRise.card ? 1 : 0)
            .animation(curve(MBMotion.enter), value: phase >= MBMomentRise.card)
            .allowsHitTesting(false)
    }

    private var dressing: some View {
        ZStack(alignment: .top) {
            if single { centreWell } else { crests; thread }
            if let seal = event.seal { sealView(seal) }
            names.offset(y: 50)
            Text(content.figureLabel).mbText(.overline, color: MB.brass).lineLimit(1)
                .frame(width: width - 40).offset(y: 106)
            figure.offset(y: 124)
            underline.offset(y: 176)
            if let line = content.perLine {
                Text(line).mbText(.caption, color: MB.inkSoft).fontWeight(.semibold).lineLimit(1)
                    .frame(width: width - 40).offset(y: 190)
            }
            rewardRow.offset(y: 208)
            well.offset(y: content.wellOffset)
        }
        .frame(width: width, height: content.cardHeight, alignment: .top)
    }

    @ViewBuilder private var rewardRow: some View {
        if content.rewardGold != nil || content.rewardOutfit != nil {
            HStack(spacing: MB.Space.m) {
                if let id = content.rewardOutfit, let outfit = GoldCosmetics.cosmetic(id) {
                    RewardChip(item: Unlockable(outfit), text: outfit.item.title, size: 40, opensPreview: false)
                }
                if let gold = content.rewardGold {
                    RewardChip(item: .gold(gold), text: "+\(gold) gold", size: 40, opensPreview: false)
                }
            }
            .frame(width: width - 40)
            .opacity(phase >= MBMomentRise.well ? 1 : 0)
            .animation(curve(MBMotion.enter), value: phase >= MBMomentRise.well)
            .accessibilityIdentifier("level-up-reward")
        }
    }

    private var crests: some View {
        let shown = phase >= MBMomentRise.crests
        let rightIcon = content.rightIcon ?? (layout == .listing ? MBIcon.exchange : nil)
        return ZStack(alignment: .top) {
            CompanyCrest(art: event.crest, size: .s78, label: content.leftName)
                .frame(width: width, alignment: .leading)
                .padding(.leading, 25)
            if rightCrest != nil {
                CompanyCrest(art: rightCrest, size: .s78, label: content.rightName ?? "")
                    .frame(width: width, alignment: .trailing)
                    .padding(.trailing, 25)
            } else if let rightIcon {
                MBIconView(rightIcon, size: 28, color: MB.brass)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(MB.portraitWell))
                    .overlay(Circle().strokeBorder(MB.brass, lineWidth: MB.Stroke.rim))
                    .padding(2)
                    .frame(width: width, alignment: .trailing)
                    .padding(.trailing, 25)
            }
        }
        .offset(y: -34)
        .scaleEffect(shown ? 1 : 0.6, anchor: .top)
        .opacity(shown ? 1 : 0)
        .animation(curve(MBMotion.reward), value: shown)
    }

    private var hasRightWell: Bool { rightCrest != nil || content.rightIcon != nil || layout == .listing }

    private func halves(_ style: StrokeStyle, _ drawn: Double, _ gradient: LinearGradient) -> some View {
        ZStack {
            MBThreadCurve(sag: 27).trim(from: 0, to: 0.5 * drawn).stroke(gradient, style: style)
            MBThreadCurve(sag: 27).trim(from: 1 - 0.5 * drawn, to: 1).stroke(gradient, style: style)
        }
    }

    @ViewBuilder private var thread: some View {
        if hasRightWell {
            let drawn = phase >= MBMomentRise.thread ? 1.0 : 0.0
            let inset: CGFloat = 25 + 68
            let span = width - 2 * inset
            let gradient = LinearGradient(colors: [MB.brass, MB.brassSpark, MB.brass], startPoint: .leading, endPoint: .trailing)
            let solid = StrokeStyle(lineWidth: MB.Stroke.thread, lineCap: .round)
            ZStack {
                halves(solid, drawn, gradient).blur(radius: 4).opacity(0.7).drawingGroup()
                halves(solid, drawn, gradient)
                halves(StrokeStyle(lineWidth: 1, lineCap: .round, dash: [3, 4]), drawn, gradient).offset(y: 3).opacity(0.5)
            }
            .frame(width: span, height: 27 + 8, alignment: .top)
            .animation(curve(MBMotion.draw), value: drawn)
        }
    }

    private var centreWell: some View {
        let shown = phase >= MBMomentRise.crests
        let landed = phase >= MBMomentRise.land
        return ZStack {
            Circle().fill(MB.portraitWell)
            if let art = content.centerArt {
                MBArt(art, contentMode: .fit).frame(width: 70, height: 70)
            } else if let text = content.centerText {
                Text(text).mbText(.displayFigure, color: MB.brassSpark).lineLimit(1)
            } else {
                MBIconView(event.family.glyph, size: 40, color: MB.brass)
            }
            Circle().strokeBorder(MB.brass, lineWidth: MB.Stroke.rim)
                .keyframeAnimator(initialValue: CGFloat(1), trigger: reduceMotion ? false : landed) { view, scale in
                    view.scaleEffect(scale)
                } keyframes: { _ in
                    KeyframeTrack {
                        SpringKeyframe(1.12, duration: 0.15)
                        SpringKeyframe(1, duration: 0.3)
                    }
                }
        }
        .frame(width: 96, height: 96)
        .padding(2)
        .background(Circle().fill(MB.ground.opacity(0.8)))
        .offset(y: -48)
        .scaleEffect(shown ? 1 : 0.6, anchor: .top)
        .opacity(shown ? 1 : 0)
        .animation(curve(MBMotion.reward), value: shown)
    }

    private func sealView(_ text: String) -> some View {
        let landed = phase >= MBMomentRise.land
        return MBSeal(text: text, feel: nil, cue: nil)
            .scaleEffect(landed ? 1 : 1.5)
            .opacity(landed ? 1 : 0)
            .offset(x: event.layout == .trophy ? 96 : 0, y: event.layout == .trophy ? -30 : 7)
            .animation(curve(MBMotion.reward), value: landed)
    }

    @ViewBuilder private var names: some View {
        if single || !hasRightWell && content.rightName == nil {
            nameColumn(content.leftName, content.leftRole).frame(width: width - 40)
        } else {
            HStack(alignment: .top, spacing: 0) {
                nameColumn(content.leftName, content.leftRole).frame(maxWidth: .infinity)
                nameColumn(content.rightName ?? "", content.rightRole ?? "").frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
        }
    }

    private func nameColumn(_ name: String, _ role: String) -> some View {
        VStack(spacing: 2) {
            Text(name).mbText(.name, color: MB.ink).lineLimit(1)
            if !role.isEmpty { Text(role).mbText(.overline, color: MB.inkFaint).lineLimit(1) }
        }
        .multilineTextAlignment(.center)
    }

    private var figureStyle: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xFFFFFF), Color(hex: 0xF1E3C3)], startPoint: .top, endPoint: .bottom)
    }

    @ViewBuilder private var figure: some View {
        if phase >= MBMomentRise.land {
            Group {
                switch content.figure {
                case .money(let v, _):
                    MBRollingFigure(
                        value: v,
                        format: { currency.amount($0) },
                        start: settled ? .value(v) : .zero,
                        duration: MBMotion.long,
                        feedback: false
                    )
                    .mbText(.displayFigure)
                case .rank(let n):
                    MBMomentCount(to: n, from: n + 40, settled: settled) { "No. \($0)" }
                        .mbText(.displayFigure)
                case .count(let n, let unit):
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        MBMomentCount(to: n, from: 0, settled: settled) { "\($0)" }
                            .mbText(.displayFigure)
                        Text(unit).mbText(.caption, color: MB.inkFaint)
                    }
                case .level(let n):
                    MBMomentCount(to: n, from: 0, settled: settled) { "\($0)" }
                        .mbText(.displayFigure)
                case .words(let w):
                    Text(w).mbText(.displayFigure).lineLimit(1).minimumScaleFactor(0.5)
                case .none:
                    EmptyView()
                }
            }
            .foregroundStyle(figureStyle)
            .shadow(color: MB.brassHi.opacity(0.34), radius: 8)
            .id(settled)
            .lineLimit(1)
            .frame(width: width - 30)
        }
    }

    @ViewBuilder private var underline: some View {
        if case .none = content.figure {
            EmptyView()
        } else {
            let shown = phase >= MBMomentRise.underline
            let line = LinearGradient(
                colors: [.clear, MB.brass.opacity(0.8), MB.brassHi, Color(hex: 0xFFF8E4)],
                startPoint: .leading, endPoint: .trailing
            )
            ZStack(alignment: .leading) {
                Rectangle().fill(line).frame(width: 270, height: 2).blur(radius: 5).opacity(0.75)
                Rectangle().fill(line).frame(width: 270, height: 2)
                MBFourPoint().fill(Color(hex: 0xFFF8E4))
                    .frame(width: 14, height: 14)
                    .offset(x: 270 - 7)
                    .opacity(shown ? 1 : 0)
                    .animation(curve(MBMotion.timed(.easeOut, MBMotion.short).delay(MBMotion.quick)), value: shown)
            }
            .frame(width: 270, height: 14, alignment: .leading)
            .mask(alignment: .leading) {
                Rectangle().frame(width: shown ? 290 : 0, height: 40)
            }
            .animation(curve(MBMotion.timed(.easeOut, MBMotion.quick).speed(MBMotion.speed)), value: shown)
        }
    }

    @ViewBuilder private var well: some View {
        let shown = phase >= MBMomentRise.well
        VStack(spacing: 6) {
            HStack(spacing: MB.Space.s) {
                Text(content.wellLeft).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(content.wellRight).mbText(.caption, color: MB.ink).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if let term = content.term, shown {
                MBTermCapsules(total: term.total, done: term.done)
            }
        }
        .padding(.horizontal, 14)
        .frame(width: width - 32)
        .frame(minHeight: 58)
        .mbFixedWell()
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : 8)
        .animation(curve(MBMotion.enter), value: shown)
    }
}

private struct MBMomentClosing: View {
    let title: String
    let lines: [String]
    let width: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(title).mbText(.overline, color: MB.brass)
            MBRowStack {
                ForEach(Array(lines.enumerated()), id: \.offset) { (_: Int, line: String) in
                    MBRow(title: line, leading: {
                        MBIconView(.check, size: 16, color: MB.brass)
                    }, trailing: { EmptyView() })
                }
            }
        }
        .padding(MB.Space.l)
        .frame(width: width, alignment: .topLeading)
        .mbGlassCard()
    }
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
    @State private var phase = 0
    @State private var jumping = false
    @State private var settled = false
    @State private var staged = 0
    @State private var exiting = false
    @State private var page = 0
    @State private var cardX: CGFloat = 0
    @State private var paintingShown = false
    @State private var runner: Task<Void, Never>?

    private var content: MBMomentContent {
        event.moment ?? MBMomentContent.plain(event, date: dateText)
    }

    private var cardPages: [MBMomentContent] {
        let c = content
        if !c.pages.isEmpty { return c.pages }
        if c.figure == .none && c.leftName.isEmpty && !c.closingList.isEmpty { return [] }
        return [c]
    }

    private var hasClosing: Bool { !content.closingList.isEmpty }
    private var totalPages: Int { cardPages.count + (hasClosing ? 1 : 0) }
    private var onClosing: Bool { page >= cardPages.count }
    private var current: MBMomentContent { onClosing ? content : cardPages[page] }
    private var cardHeightNow: CGFloat { current.cardHeight }
    private var closingTitle: String { event.row == .alsoToday ? "Also today" : "Also won" }
    private var ready: Bool { phase >= MBMomentRise.copy }
    private var currency: Currency { store.engine?.homeCurrency ?? MBSample.currency }
    private var stagedIcon: MBIcon? { MBMomentStaging.object(event.row) }

    private func curve(_ c: Animation) -> Animation { jumping ? MBMotion.fade : c }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let cardW = w - 52
            let cardTop = max(150, 160 + (h - 190 - 160 - cardHeightNow) / 2)
            ZStack(alignment: .top) {
                backdrop(w: w, h: h, cardMid: cardTop + cardHeightNow / 2)
                if type.isAccessibilitySize {
                    ScrollView {
                        VStack(spacing: MB.Space.l) {
                            tagPill
                            headline(w: w)
                            cardLayer(cardW: cardW)
                            copy(w: w)
                        }
                        .frame(width: w)
                    }
                    .safeAreaInset(edge: .bottom) {
                        continueButton
                            .padding(.horizontal, 26)
                            .padding(.bottom, 50)
                    }
                    .padding(.top, 65)
                } else {
                    tagPill
                        .padding(.top, 65)
                    headline(w: w)
                        .padding(.top, 113)
                    MBGoldDust(layer: .front)
                        .allowsHitTesting(false)
                    cardLayer(cardW: cardW)
                        .padding(.top, cardTop)
                    copy(w: w)
                        .padding(.top, cardTop + cardHeightNow + 18)
                    continueButton
                        .padding(.horizontal, 26)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 50)
                }
            }
            .frame(width: w, height: h, alignment: .top)
            .contentShape(Rectangle())
            .onTapGesture { tap() }
        }
        .ignoresSafeArea()
        .opacity(exiting ? 0 : 1)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { if ready { finish() } }
        .onAppear { start() }
        .onDisappear { runner?.cancel() }
    }

    private func backdrop(w: CGFloat, h: CGFloat, cardMid: CGFloat) -> some View {
        ZStack {
            MB.groundDeep.opacity(phase >= MBMomentRise.scrim ? 1 : 0)
                .animation(curve(MBMotion.timed(.easeOut, MBMotion.short).speed(MBMotion.speed)), value: phase >= MBMomentRise.scrim)
            if let id = event.painting {
                MBArt(.painting(id))
                    .aspectRatio(contentMode: .fill)
                    .frame(width: w, height: h, alignment: .top)
                    .clipped()
                    .opacity(paintingShown ? 0.55 : 0)
                    .mask(
                        LinearGradient(
                            stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 0.85)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
            }
            let bloom = phase >= MBMomentRise.scrim
            RadialGradient(colors: [MB.brassHi.opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: 280)
                .frame(width: 560, height: 560)
                .position(x: w / 2, y: cardMid)
                .opacity(bloom ? 1 : 0)
                .scaleEffect(bloom ? 1 : 0.8)
                .animation(curve(MBMotion.timed(.easeOut, MBMotion.medium).speed(MBMotion.speed)), value: bloom)
            VStack(spacing: 0) {
                LinearGradient(colors: [MB.brassHi.opacity(0.14), .clear], startPoint: .top, endPoint: .bottom).frame(height: 180)
                Spacer()
                LinearGradient(colors: [.clear, MB.brassHi.opacity(0.10)], startPoint: .top, endPoint: .bottom).frame(height: 180)
            }
            MBRays(turning: !reduceMotion)
                .position(x: w / 2, y: cardMid)
                .opacity(0.5)
            ZStack {
                Circle().strokeBorder(MB.brass.opacity(0.14), lineWidth: MB.Stroke.hair).frame(width: 428, height: 428)
                Circle().strokeBorder(MB.brass.opacity(0.12), style: StrokeStyle(lineWidth: MB.Stroke.hair, dash: [3, 6])).frame(width: 536, height: 536)
                Circle().strokeBorder(MB.brass.opacity(0.08), lineWidth: MB.Stroke.hair).frame(width: 660, height: 660)
            }
            .position(x: w / 2, y: cardMid)
            MBGoldDust(layer: .far)
            if let icon = stagedIcon {
                MBMomentObject(icon: icon, stage: staged, jumping: jumping)
                    .position(x: w / 2, y: cardMid)
            }
        }
        .frame(width: w, height: h)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var tagPill: some View {
        MBStatusPill(text: current.tag.isEmpty ? content.tag : current.tag, state: .mark)
            .offset(y: phase >= MBMomentRise.headline ? 0 : -10)
            .opacity(phase >= MBMomentRise.headline ? 1 : 0)
            .animation(curve(MBMotion.enter), value: phase >= MBMomentRise.headline)
    }

    private func headline(w: CGFloat) -> some View {
        let shown = phase >= MBMomentRise.headline
        return Text(current.headline.isEmpty ? content.headline : current.headline)
            .mbText(.momentTitle)
            .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFFFDF7), Color(hex: 0xEBDCBC)], startPoint: .top, endPoint: .bottom))
            .shadow(color: MB.brassHi.opacity(0.28), radius: 9)
            .multilineTextAlignment(.center)
            .frame(width: w - 60)
            .offset(y: shown ? 0 : 12)
            .opacity(shown ? 1 : 0)
            .animation(curve(MBMotion.enter), value: shown)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($titleFocused)
    }

    private func cardLayer(cardW: CGFloat) -> some View {
        let shown = phase >= MBMomentRise.card
        return Group {
            if onClosing {
                MBMomentClosing(title: closingTitle, lines: content.closingList, width: cardW)
            } else {
                MBMomentCard(
                    event: event, content: current, currency: currency, phase: phase,
                    jumping: jumping, settled: settled, width: cardW
                )
            }
        }
        .scaleEffect(exiting ? 0.96 : (shown ? 1 : 0.94))
        .offset(x: cardX, y: exiting ? 24 : (shown ? 0 : 24))
        .opacity(exiting ? 0 : (shown ? 1 : 0))
        .animation(curve(exiting ? MBMotion.exit : MBMotion.enter), value: shown)
        .animation(MBMotion.exit, value: exiting)
    }

    private func copy(w: CGFloat) -> some View {
        let shown = ready
        let text = onClosing ? "" : current.copy
        return Text(styled(text, bold: onClosing ? [] : current.bold))
            .multilineTextAlignment(.center)
            .frame(width: w - 60)
            .opacity(shown ? 1 : 0)
            .animation(curve(MBMotion.timed(.easeOut, MBMotion.quick).speed(MBMotion.speed)), value: shown)
            .accessibilityHidden(true, isEnabled: text.isEmpty)
    }

    private func styled(_ text: String, bold: [String]) -> AttributedString {
        var out = AttributedString(text)
        out.font = MBFont.font(MBTextRole.body, type).weight(.medium)
        out.foregroundColor = MB.inkSoft
        for run in bold {
            if let r = out.range(of: run) {
                out[r].font = MBFont.font(.bodyStrong, type)
                out[r].foregroundColor = MB.ink
            }
        }
        return out
    }

    private var continueButton: some View {
        Button { advance() } label: {
            HStack(spacing: MB.Space.s) {
                Text("Continue")
                MBIconView(.arrowRight, size: 12, color: MB.brass)
                    .frame(width: 22, height: 22)
                    .overlay(Circle().strokeBorder(MB.brass, lineWidth: MB.Stroke.hair))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .accessibilityIdentifier("moment-continue")
        .opacity(ready && !exiting ? 1 : 0)
        .offset(y: ready ? 0 : 16)
        .allowsHitTesting(ready)
        .animation(curve(MBMotion.enter), value: ready)
    }

    private func start() {
        dateText = store.engine.map { GameCalendar.dateString(week: $0.state.week) } ?? ""
        titleFocused = true
        prewarm()
        play(first: true)
    }

    private func prewarm() {
        var names: [String] = []
        if let id = event.painting { names.append(id) }
        let scale = UIScreen.main.scale
        let painting = event.painting
        var crestKeys: [MBArtKey] = []
        if let c = event.crest { crestKeys.append(c) }
        if case .crestPair(_, let right)? = event.lead, let right { crestKeys.append(right) }
        let wanted = names
        Task { @MainActor in
            for key in crestKeys {
                if case .file(let n) = key, let s = ArtAsset.source(n) {
                    _ = await ArtLoader.shared.image(s, pixels: ArtLoader.bucket(points: CGSize(width: 78, height: 78), scale: scale), scale: scale)
                }
            }
            if painting != nil, let n = wanted.first, let s = ArtAsset.source(n) {
                let px = ArtLoader.bucket(points: UIScreen.main.bounds.size, scale: scale)
                if await ArtLoader.shared.image(s, pixels: px, scale: scale) != nil {
                    withAnimation(MBMotion.timed(.easeOut, MBMotion.short)) { paintingShown = true }
                }
            }
        }
    }

    private func schedule(first: Bool) -> [(ms: Int, run: () -> Void)] {
        let c = current
        let lead = first && stagedIcon != nil ? MBMomentStaging.lead : 0
        var list: [(ms: Int, run: () -> Void)] = []
        for beat in MBMomentRise.beats(first: first, lead: lead) {
            list.append((beat.ms, { phase = beat.phase }))
        }
        if first {
            list.append((0, {
                MBHaptics.play(.momentRise)
                MBSound.play(.momentRise)
            }))
        }
        if lead > 0 {
            list.append((60, { staged = 1 }))
            list.append((lead - 120, { staged = 2 }))
        }
        list.append((1100 + lead, { MBHaptics.play(c.landFeel) }))
        for (i, cue) in c.landSounds.enumerated() {
            list.append((1100 + lead + i * 120, { MBSound.play(cue) }))
        }
        if case .money = c.figure, let size = event.size {
            list.append((1220 + lead, { MBHaptics.play(.moneyIn(size)) }))
        }
        if c.landFeel != .figureLand {
            list.append((1800 + lead, { MBHaptics.play(.figureLand) }))
        }
        if !c.landSounds.contains(.figureLand) {
            list.append((1800 + lead, { MBSound.play(.figureLand) }))
        }
        return list.enumerated().sorted { ($0.element.ms, $0.offset) < ($1.element.ms, $1.offset) }.map { $0.element }
    }

    private func play(first: Bool) {
        runner?.cancel()
        let c = current
        if reduceMotion {
            runner = Task { @MainActor in
                if first {
                    MBHaptics.play(.momentRise)
                    MBSound.play(.momentRise)
                }
                jumping = true
                settled = true
                staged = 2
                withAnimation(MBMotion.fade) { phase = MBMomentRise.copy }
                await MBMotion.sleep(0.15)
                if Task.isCancelled { return }
                MBHaptics.play(c.landFeel)
                if let cue = c.landSounds.first { MBSound.play(cue) }
            }
            return
        }
        jumping = false
        settled = false
        if !first { phase = MBMomentRise.headline }
        let events = schedule(first: first)
        runner = Task { @MainActor in
            var clock = first ? 0 : 350
            for item in events {
                let wait = item.ms - clock
                if wait > 0 { await MBMotion.sleep(Double(wait) / 1000) }
                if Task.isCancelled { return }
                clock = max(clock, item.ms)
                if !first && item.ms == 350 {
                    withAnimation(MBMotion.enter) { cardX = 0 }
                }
                item.run()
            }
        }
    }

    private func tap() {
        if ready { advance() } else { skip() }
    }

    private func skip() {
        runner?.cancel()
        withAnimation(MBMotion.fade) {
            jumping = true
            settled = true
            staged = 2
            cardX = 0
            phase = MBMomentRise.copy
        }
    }

    private func advance() {
        guard ready, !exiting else { return }
        if page < totalPages - 1 {
            runner?.cancel()
            withAnimation(MBMotion.exit) { cardX = -420 }
            Task { @MainActor in
                await MBMotion.sleep(0.32)
                page += 1
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) {
                    cardX = 420
                    phase = MBMomentRise.headline
                    jumping = false
                    settled = false
                }
                play(first: false)
            }
        } else {
            finish()
        }
    }

    private func finish() {
        guard !exiting else { return }
        withAnimation(MBMotion.timed(.easeOut, MBMotion.quick).speed(MBMotion.speed)) { exiting = true }
        let id = event.id
        Task { @MainActor in
            await MBMotion.sleep(0.25)
            center.resolve(id)
        }
    }
}
