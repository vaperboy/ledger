import SwiftUI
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

/// The player's card: the picture or card behind, the portrait in a level ring, the name with its marks and a strip of showcased pieces.
struct MBFounderCard: View {
    enum Stage { case live, still }

    var summary: PlayerCardData
    var stage: Stage = .live
    var backdrop: FounderBackdrop? = nil
    var badges: [String] = []
    var badgeTexts: [String] = []
    var supporter = false
    var hallOfFame = false
    var strip: [Unlockable] = []
    var levelProgress: Double = 0
    var onName: (() -> Void)? = nil

    @State private var shownName = ""
    @State private var ring = 0.0
    @Environment(\.mbMotion) private var motion

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous) }

    var body: some View {
        VStack(spacing: MB.Space.m) {
            portrait
            nameRow
            if !badgeTexts.isEmpty {
                HStack(spacing: MB.Space.xs) {
                    ForEach(badgeTexts.prefix(2), id: \.self) { (t: String) in MBPill(text: t, direction: .flat) }
                }
            }
            let line: String = [summary.title, summary.levelText].filter { (s: String) -> Bool in !s.isEmpty }.joined(separator: " \u{00B7} ")
            if !line.isEmpty { Text(line).mbText(.body, color: MB.inkSoft).lineLimit(1) }
            if let note = summary.privateNote {
                Text(note).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.center)
            } else {
                figures
                if stage == .live { goldStrip }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(MB.Space.l)
        .background { layers }
        .clipShape(shape)
        .overlay(shape.strokeBorder(MB.brassEdge, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("profile-card")
        .onAppear { shownName = summary.name; withAnimation(MBMotion.resolved(.gauge)) { ring = levelProgress } }
        .onChange(of: levelProgress) { _, new in withAnimation(MBMotion.resolved(.gauge)) { ring = new } }
        .onChange(of: summary.name) { _, new in fill(new) }
    }

    @ViewBuilder private var layers: some View {
        ZStack {
            switch backdrop {
            case .picture(let r)?: BackdropFill(reward: r, scrim: 0.12)
            case .card(let d)?: CardFace(def: d, radius: 0, live: stage == .live)
            case nil: MB.groundDeep
            }
            MB.ground.opacity(0.55)
        }
    }

    private var portrait: some View {
        ZStack {
            Circle().stroke(MB.brassHi.opacity(0.16), lineWidth: MB.Stroke.rim)
            Circle().trim(from: 0, to: ring).stroke(MB.brassHi, style: StrokeStyle(lineWidth: MB.Stroke.rim, lineCap: .round)).rotationEffect(.degrees(-90))
            AvatarHead(look: summary.avatar, size: 96)
        }
        .frame(width: 112, height: 112)
        .accessibilityHidden(true)
    }

    private var nameRow: some View {
        HStack(spacing: MB.Space.xs) {
            nameLabel
            if hallOfFame { HallOfFameMark() }
            ForEach(badges, id: \.self) { (id: String) in
                if let b = ProfileBadge(rawValue: id) { ProfileBadgeMark(badge: b) }
            }
            if supporter { SupporterMark() }
        }
        .frame(minHeight: 44)
    }

    @ViewBuilder private var nameLabel: some View {
        let text = Text(shownName).mbText(.screenTitle, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
        if let onName {
            Button { MBHaptics.play(.tick); onName() } label: { text.frame(minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel(summary.name + ", rename")
                .accessibilityIdentifier("rename-" + summary.name)
        } else {
            text.accessibilityLabel(summary.name)
        }
    }

    @ViewBuilder private var figures: some View {
        if !summary.figures.isEmpty {
            HStack(spacing: MB.Space.s) {
                ForEach(summary.figures.prefix(3)) { (f: PlayerCardFigure) in
                    VStack(spacing: 1) {
                        Text(f.value).mbText(.smallFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
                        Text(f.title).mbText(.micro, color: MB.inkSoft).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var goldStrip: some View {
        HStack(spacing: MB.Space.xs) {
            ForEach(0..<6, id: \.self) { (i: Int) in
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

    private func fill(_ new: String) {
        if motion.reduceMotion || new.count < 2 { shownName = new; return }
        shownName = ""
        Task { @MainActor in
            for ch in new {
                shownName.append(ch)
                if shownName.count == 1 { MBHaptics.play(.press) }
                try? await Task.sleep(nanoseconds: 30_000_000)
            }
        }
    }
}
