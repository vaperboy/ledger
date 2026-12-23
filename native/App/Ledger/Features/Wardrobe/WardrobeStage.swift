import SwiftUI
import Simulation

struct WardrobeStage: View {
    var look: AvatarLook
    var backdrop: SeasonReward?
    var card: CardDef?
    var flair: SeasonReward?
    var trying: Bool
    var changeKey: Int
    var backdropOnly = false

    @Environment(\.mbMotion) private var motion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var frame: RoundedRectangle { RoundedRectangle(cornerRadius: MB.Radius.well, style: .continuous) }

    private var bigType: Bool { typeSize >= .accessibility1 }

    private var avatarTransition: AnyTransition {
        if motion.reduceMotion { return AnyTransition.opacity.animation(MBMotion.fade) }
        let out: AnyTransition = AnyTransition.offset(y: 8).combined(with: .opacity).animation(MBMotion.fade)
        let into: AnyTransition = AnyTransition.offset(y: 12).combined(with: .opacity).animation(MBMotion.enter)
        return .asymmetric(insertion: into, removal: out)
    }

    private var spoken: String {
        let outfit: String = AvatarParts.outfits.first { (o: OutfitDef) -> Bool in o.id == look.outfit }?.title ?? "an outfit"
        var text: String = "Your character, wearing " + outfit
        if let backdrop { text += ", on " + backdrop.title + " backdrop" } else if let card { text += ", on " + card.name }
        return trying ? text + ", trying on" : text
    }

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            let h: CGFloat = g.size.height
            ZStack(alignment: .bottom) {
                ground
                if !backdropOnly {
                    HalfBodyAvatar(look: look, width: min(h / AvatarArt.aspect, g.size.width * 0.6))
                        .id(changeKey)
                        .transition(avatarTransition)
                }
            }
            .frame(width: g.size.width, height: h, alignment: .bottom)
            .clipShape(frame)
            .overlay(frame.strokeBorder(MBInk(MB.ink).opacity(0.55), lineWidth: MB.Stroke.rim).allowsHitTesting(false))
            .overlay(alignment: .topTrailing) {
                if let flair {
                    FlairMark(reward: flair, size: 48).padding(MB.Space.m)
                }
            }
            .overlay(alignment: .topLeading) {
                if trying { MBStatusPill(text: "Trying on", state: .live, overPicture: true).padding(MB.Space.m).transition(.opacity) }
            }
            .animation(MBMotion.enter, value: changeKey)
            .animation(MBMotion.enter, value: trying)
        }
        .containerRelativeFrame(.vertical, alignment: .top) { (len: CGFloat, _: Axis) -> CGFloat in bigType ? 140 : min(150, max(130, len * 0.18)) }
        .padding(-MB.Space.l)
        .padding(MB.Space.s)
        .mbCard(radius: MB.Radius.card)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    @ViewBuilder private var ground: some View {
        ZStack {
            if backdrop == nil && card == nil {
                WardrobeStudio().transition(.opacity)
            } else {
                RadialGradient(colors: [MB.cardGlow, Color.clear], center: .bottom, startRadius: 0, endRadius: 320)
            }
            if let backdrop {
                BackdropFill(reward: backdrop, scrim: 0.12).transition(.opacity)
            } else if let card {
                CardFace(def: card, radius: 0, live: true).transition(.opacity)
            }
        }
        .animation(MBMotion.enter, value: backdrop?.id ?? card?.id ?? "")
    }
}

struct WardrobeStudio: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [MB.brass.opacity(0.10), MB.well], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [MB.brassHi.opacity(0.30), Color.clear], center: .init(x: 0.5, y: 0.95), startRadius: 0, endRadius: 200)
            VStack(spacing: 0) {
                Spacer()
                Rectangle().fill(MBInk(MB.ink).opacity(0.08)).frame(height: 1)
                Rectangle().fill(MB.shadowInk.opacity(0.25)).frame(height: 22)
            }
        }
    }
}
