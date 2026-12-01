import SwiftUI

struct MBChatHeader: View {
    let party: MBTalkParty
    let status: MBTalkStatus
    let title: String
    var fallbackIcon: MBIcon = .person
    let onBack: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    private var statusText: String {
        switch status {
        case .needsAnswer: return "Needs decision"
        case .waiting: return "Waiting"
        case .resolved: return "Resolved"
        case .closed: return "Closed"
        }
    }

    private var statusColour: Color {
        switch status {
        case .needsAnswer: return MB.brass
        case .waiting: return MB.info
        case .resolved: return MB.gain
        case .closed: return MB.inkFaint
        }
    }

    private var statusMark: MBIcon {
        switch status {
        case .needsAnswer: return .bell
        case .waiting: return .hourglass
        case .resolved: return .check
        case .closed: return .lock
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBRoundButton(icon: .back, label: "Back", size: 40, action: onBack)
            HStack(spacing: MB.Space.gutter) {
                badge
                VStack(alignment: .leading, spacing: 2) {
                    Text(party.name).mbText(.screenTitle, color: MB.ink).lineLimit(1)
                    Text(party.role).mbText(.caption, color: MB.brass).fontWeight(.semibold).lineLimit(1)
                    if typeSize.isAccessibilitySize { pill }
                }
                Spacer(minLength: MB.Space.s)
                if !typeSize.isAccessibilitySize { pill }
            }
            HStack(spacing: 6) {
                MBIconView(statusMark, size: 16, color: statusColour)
                Text(title).mbText(.cardTitle, color: MB.ink).lineLimit(2)
            }
            .animation(MBMotion.fade, value: status)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.gutter)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { MBHairline() }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var badge: some View {
        if let face = party.face {
            MBPortrait(face: face, name: party.name, mood: party.mood, size: .m, label: party.name, ring: party.mood == nil ? .none : .mood)
                .animation(MBMotion.gauge, value: party.mood)
        } else if let crest = party.crest {
            MBCrestWell(art: crest, size: .s44, label: party.name)
        } else {
            MBIconView(party.icon ?? fallbackIcon, size: MB.Icon.l, color: MB.brass)
                .frame(width: 40, height: 40)
                .mbWell(radius: 20)
                .overlay(Circle().strokeBorder(MB.brass.opacity(0.4), lineWidth: 1.5))
        }
    }

    private var pill: some View {
        HStack(spacing: 6) {
            Circle().fill(statusColour).frame(width: 6, height: 6)
            Text(statusText).mbSmallText(11, 700, statusColour)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .frame(minHeight: 22)
        .background(Capsule().fill(MB.well))
        .overlay(Capsule().strokeBorder(MB.hairStrong, lineWidth: MB.Stroke.hair))
        .id(status)
        .transition(.opacity)
        .animation(MBMotion.fade, value: status)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Status: \(statusText)")
    }
}
