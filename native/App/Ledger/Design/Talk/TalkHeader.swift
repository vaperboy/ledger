import SwiftUI
import GameCore

struct TalkHeader: View {
    let model: TalkModel

    @Environment(\.dynamicTypeSize) private var typeSize

    private var statusText: String {
        switch model.status {
        case .needsAnswer: return model.kind.isTrade ? "Your move" : "Needs decision"
        case .waiting: return "Waiting"
        case .resolved: return "Resolved"
        case .closed: return "Closed"
        }
    }

    private var statusColour: Color {
        switch model.status {
        case .needsAnswer: return MB.brass
        case .waiting: return MB.info
        case .resolved: return MB.gain
        case .closed: return MB.inkFaint
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.gutter) {
                avatar
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(model.party.name).mbText(.cardTitle, color: MB.ink).lineLimit(1)
                    Text(model.title).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !typeSize.isAccessibilitySize { pill }
            }
            if typeSize.isAccessibilitySize { pill }
            if let patience = model.patience { meter(patience) }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.gutter)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { MBHairline() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("talk-header")
    }

    @ViewBuilder
    private var avatar: some View {
        let party: MBTalkParty = model.party
        if party.isManager {
            MBPortrait(manager: party.managerMood, size: .m)
        } else if let face = party.face {
            MBPortrait(face: face, name: party.name, mood: party.mood, size: .m, label: party.name, ring: .none)
        } else if let crest = party.crest {
            CompanyCrest(art: crest, size: .s44, label: party.name)
        } else {
            MBIconView(party.icon ?? model.kind.icon, size: MB.Icon.l, color: MB.brass)
                .frame(width: 40, height: 40)
                .mbWell(radius: 20)
                .overlay(Circle().strokeBorder(MB.brass.opacity(0.4), lineWidth: 1.5))
        }
    }

    private var pill: some View {
        HStack(spacing: 6) {
            Circle().fill(statusColour).frame(width: 6, height: 6)
            Text(statusText).mbSmallText(12, 700, statusColour)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .frame(minHeight: 22)
        .background(Capsule().fill(MB.well))
        .overlay(Capsule().strokeBorder(MB.hairStrong, lineWidth: MB.Stroke.hair))
        .animation(MBMotion.fade, value: model.status)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Status: \(statusText)")
    }

    private func meter(_ patience: TalkPatience) -> some View {
        HStack(spacing: MB.Space.s) {
            Text("Patience").mbText(.caption, color: MB.inkSoft)
            GeometryReader { (geo: GeometryProxy) in
                ZStack(alignment: .leading) {
                    Capsule().fill(MB.well)
                    Capsule().fill(patience.fraction > 0.34 ? MB.brass : MB.loss)
                        .frame(width: geo.size.width * patience.fraction)
                }
            }
            .frame(height: 6)
            .overlay(Capsule().strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Patience \(patience.left) of \(patience.total)")
        .accessibilityIdentifier("talk-patience")
    }
}
