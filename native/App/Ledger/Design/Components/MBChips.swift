import SwiftUI

private struct MBSmallText: ViewModifier {
    let size: CGFloat
    let weight: CGFloat
    let color: Color
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    func body(content: Content) -> some View {
        let styled = content
            .font(MBFont.custom(size: size, weight: weight, figure: true, relativeTo: .caption2, type: type, family: palette.fonts.figure))
            .foregroundStyle(palette.ink(color, accent))
        if type.isAccessibilitySize {
            styled.minimumScaleFactor(1).lineLimit(nil)
        } else {
            styled.lineLimit(1)
        }
    }
}

extension View {
    func mbSmallText(_ size: CGFloat, _ weight: CGFloat, _ color: Color) -> some View {
        modifier(MBSmallText(size: size, weight: weight, color: color))
    }
}

struct MBChip: View {
    let title: String
    var icon: MBIcon? = nil
    var isSelected = false
    let action: () -> Void

    private static let iconSize: CGFloat = 16

    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        if palette.isPhone { phone } else { game }
    }

    private var phone: some View {
        let shape = RoundedRectangle(cornerRadius: palette.look.radii.segment, style: .continuous)
        return Button(action: action) {
            HStack(spacing: MB.Space.snug) {
                if let icon { MBIconView(icon, size: Self.iconSize, color: isSelected ? MB.ink : MB.inkSoft) }
                Text(title).mbText(.buttonS, color: isSelected ? MB.ink : MB.inkSoft).mbOneLine()
            }
            .padding(.horizontal, MB.Space.l)
            .frame(minHeight: MBPhoneGlass.chipHeight)
            .background(shape.fill(isSelected ? palette.look.selected : Color.clear))
            .overlay { if !isSelected { shape.strokeBorder(palette.edge, lineWidth: MB.Stroke.hair) } }
        }
        .buttonStyle(MBTouchPressStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var game: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { MBIconView(icon, size: Self.iconSize, color: isSelected ? MB.brass : MB.ink) }
                Text(title).mbText(.buttonS, color: isSelected ? MB.brass : MB.ink).mbOneLine(shrinkTo: 0.7)
            }
            .padding(.horizontal, MB.Space.l)
            .frame(minHeight: MBPhoneGlass.chipHeight)
            .background {
                if isSelected {
                    Capsule().fill(MBInk(MB.selectedTop))
                } else if let player = palette.player {
                    Capsule().fill(player.tile)
                } else {
                    Capsule().fill(Color.clear).mbGlass(Capsule())
                }
            }
            .overlay {
                if isSelected {
                    Capsule().strokeBorder(MBInk(MB.selectedEdge), lineWidth: MB.Stroke.hair)
                } else {
                    Capsule().strokeBorder(MBEdge(MB.cardEdge), lineWidth: MB.Stroke.hair)
                }
            }
        }
        .buttonStyle(MBTouchPressStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct MBTriangle: Shape {
    var up: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        if up {
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
        p.closeSubpath()
        return p
    }
}

struct MBPill: View {
    enum Direction { case up, down, flat }

    let text: String
    var direction: Direction = .flat
    var spoken: String? = nil
    var tint: (fill: Color, ink: Color)? = nil
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private var fill: Color {
        if let tint { return tint.fill }
        switch direction {
        case .up: return MB.gain
        case .down: return MB.loss
        case .flat: return MB.well
        }
    }

    private var ink: Color {
        if let tint { return tint.ink }
        switch direction {
        case .up: return MB.gainInk
        case .down: return MB.lossInk
        case .flat: return MB.inkSoft
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            if direction != .flat {
                MBTriangle(up: direction == .up).fill(palette.ink(ink, accent)).frame(width: 7, height: 6)
            }
            Text(text).mbSmallText(12, 800, ink)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .frame(minHeight: 20)
        .background(Capsule().fill(palette.ink(fill, accent)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken ?? text)
    }
}

struct MBStatusPill: View {
    enum State { case ok, tight, bad, closed, live, mark }

    let text: String
    var state: State = .ok
    var overPicture = false
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private var dot: Color {
        switch state {
        case .ok: return MB.gain
        case .tight: return MB.caution
        case .bad: return MB.loss
        case .closed: return MB.inkFaint
        case .live: return MB.brassHi
        case .mark: return MB.brass
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(palette.ink(dot, accent)).frame(width: 6, height: 6)
            label
        }
        .padding(.horizontal, state == .mark ? 10 : 9)
        .padding(.vertical, state == .mark ? 4 : 3)
        .frame(minHeight: state == .mark ? 26 : 22)
        .background {
            if state == .mark {
                Capsule().fill(palette.isPhone ? accent.color.opacity(MBPhoneGlass.iconWell) : palette.onPage(MB.brassWash))
            } else if overPicture {
                Capsule().fill(MB.picturePlate)
            } else {
                Capsule().fill(palette.well)
            }
        }
        .overlay(Capsule().strokeBorder(state == .mark ? (palette.isPhone ? Color.clear : palette.onPage(MB.brassWashEdge)) : palette.ink(MB.hairStrong, accent), lineWidth: MB.Stroke.hair))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state == .mark ? text : "Status: \(text)")
    }

    @ViewBuilder private var label: some View {
        if state == .mark {
            Text(text).mbText(.overline, color: MB.brass).mbOneLine(shrinkTo: 0.7)
        } else {
            Text(text).mbSmallText(12, 700, dot).fixedSize(horizontal: !type.isAccessibilitySize, vertical: true)
        }
    }
}

struct MBSeal: View {
    enum Tone { case gold, alarm }

    let text: String
    var tone: Tone = .gold
    var feel: MBFeel? = .sealThud
    var cue: MBSoundCue? = .stamp
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        let alarm = tone == .alarm
        HStack(spacing: 6) {
            ZStack {
                Circle().fill(alarm ? MB.alarm : palette.ink(MB.brassInk, accent))
                MBIconView(.check, size: 11, color: alarm ? MB.alarmInk : MB.litBrass)
            }
            .frame(width: 18, height: 18)
            Text(text).mbText(.overline, color: alarm ? MB.alarmInk : MB.brassInk).mbOneLine(shrinkTo: 0.7)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 12)
        .frame(minHeight: 28)
        .background(Capsule().fill(alarm ? MB.alarmLo : palette.ink(MB.litBrass, accent)))
        .overlay {
            if alarm { Capsule().strokeBorder(MB.alarm, lineWidth: 1.5) }
        }
        .padding(2.5)
        .background(Capsule().fill(palette.ground.opacity(0.9)))
        .shadow(color: Color.black.opacity(0.4), radius: 6, x: 0, y: 6)
        .onAppear {
            if let feel { MBHaptics.play(feel) }
            if let cue { MBSound.play(cue) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Seal: \(text)")
    }
}

struct MBBadge: View {
    let count: Int
    @State private var bumps = 0
    @Environment(\.mbMotion) private var motion
    @Environment(\.mbPalette) private var palette

    private struct Frame {
        var scale = 1.0
        var opacity = 1.0
    }

    var body: some View {
        let reduce = motion.reduceMotion
        Text(count > 9 ? "9+" : "\(count)")
            .mbSmallText(12, 700, MB.badgeInk)
            .monospacedDigit()
            .fixedSize()
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 18)
            .background(Capsule().fill(MB.badge))
            .padding(1.5)
            .background(Capsule().fill(palette.ground))
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .keyframeAnimator(initialValue: Frame(), trigger: bumps) { view, f in
                view.scaleEffect(f.scale).opacity(f.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    SpringKeyframe(reduce ? 1.0 : 1.18, duration: 0.18, spring: .init(response: 0.45, dampingRatio: 0.65))
                    SpringKeyframe(1.0, duration: 0.4, spring: .init(response: 0.45, dampingRatio: 0.65))
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(reduce ? 0.6 : 1.0, duration: 0.075)
                    LinearKeyframe(1.0, duration: 0.075)
                }
            }
            .onChange(of: count) { old, new in
                if new > old { bumps += 1 }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(count) new")
    }
}

extension View {
    func mbCornerPin(_ inset: CGFloat) -> some View {
        alignmentGuide(.trailing) { d in d[HorizontalAlignment.center] + inset }
            .alignmentGuide(.top) { d in d[VerticalAlignment.center] - inset }
    }
}

struct MBNewDot: View {
    @State private var settled = false
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        Circle()
            .fill(palette.ink(MB.brassHi, accent))
            .frame(width: 6, height: 6)
            .scaleEffect(settled ? 1.0 : 1.4)
            .onAppear { withAnimation(MBMotion.enter) { settled = true } }
            .accessibilityLabel("New")
    }
}
