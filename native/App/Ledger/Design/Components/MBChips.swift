import SwiftUI

/// Small text at a fixed design size and weight that still follows Dynamic Type, with tabular digits.
private struct MBSmallText: ViewModifier {
    let size: CGFloat
    let weight: CGFloat
    let color: Color
    @Environment(\.dynamicTypeSize) private var type

    func body(content: Content) -> some View {
        content
            .font(MBFont.custom(size: size, weight: weight, figure: true, relativeTo: .caption2, type: type))
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

private extension View {
    func mbSmallText(_ size: CGFloat, _ weight: CGFloat, _ color: Color) -> some View {
        modifier(MBSmallText(size: size, weight: weight, color: color))
    }
}

/// Press scale and a tick on release for the chips that are buttons.
private struct MBChipPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(configuration.isPressed ? MBMotion.pressDown : MBMotion.release, value: configuration.isPressed)
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
            .modifier(MBChipFeedback(pressed: configuration.isPressed))
    }
}

private struct MBChipFeedback: ViewModifier {
    let pressed: Bool
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .opacity(isEnabled ? 1 : 0.45)
            .onChange(of: pressed) { old, new in
                guard old, !new, isEnabled else { return }
                MBHaptics.play(.tick)
                MBSound.play(.tap)
            }
    }
}

/// An answer or a filter: a glass capsule, or flat with a gold ring when selected.
struct MBChip: View {
    let title: String
    var icon: MBIcon? = nil
    var isSelected = false
    let action: () -> Void

    private static let iconSize: CGFloat = 16

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { MBIconView(icon, size: Self.iconSize, color: isSelected ? MB.brass : MB.ink) }
                Text(title).mbText(.buttonS, color: isSelected ? MB.brass : MB.ink).lineLimit(1)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 40)
            .background {
                if isSelected {
                    Capsule().fill(MB.selectedTop)
                } else {
                    Capsule().fill(Color.clear).mbGlass(Capsule())
                }
            }
            .overlay {
                if isSelected {
                    Capsule().strokeBorder(MB.selectedEdge, lineWidth: MB.Stroke.hair)
                } else {
                    Capsule().strokeBorder(MB.cardEdge, lineWidth: MB.Stroke.hair)
                }
            }
        }
        .buttonStyle(MBChipPressStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct MBTriangle: Shape {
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

/// A change pill: green up, red down, quiet when flat.
struct MBPill: View {
    enum Direction { case up, down, flat }

    let text: String
    var direction: Direction = .flat
    var spoken: String? = nil

    private var fill: Color {
        switch direction {
        case .up: return MB.gain
        case .down: return MB.loss
        case .flat: return MB.well
        }
    }

    private var ink: Color {
        switch direction {
        case .up: return MB.gainInk
        case .down: return MB.lossInk
        case .flat: return MB.inkSoft
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            if direction != .flat {
                MBTriangle(up: direction == .up).fill(ink).frame(width: 7, height: 6)
            }
            Text(text).mbSmallText(11, 800, ink)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .frame(minHeight: 20)
        .background(Capsule().fill(fill))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken ?? text)
    }
}

/// A state with a dot: healthy, tight, bad, closed or live.
struct MBStatusPill: View {
    enum State { case ok, tight, bad, closed, live }

    let text: String
    var state: State = .ok
    var overPicture = false

    private var dot: Color {
        switch state {
        case .ok: return MB.gain
        case .tight: return MB.caution
        case .bad: return MB.loss
        case .closed: return MB.inkFaint
        case .live: return MB.brassHi
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(dot).frame(width: 6, height: 6)
            Text(text).mbSmallText(11, 700, dot)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .frame(minHeight: 22)
        .background {
            if overPicture {
                Capsule().fill(Color.clear).mbGlass(Capsule())
            } else {
                Capsule().fill(MB.well)
            }
        }
        .overlay(Capsule().strokeBorder(MB.hairStrong, lineWidth: MB.Stroke.hair))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Status: \(text)")
    }
}

/// The line above a moment, such as "New contract · 2 Feb 2027".
struct MBTag: View {
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(MB.brass).frame(width: 6, height: 6)
            Text(text).mbText(.overline, color: MB.brass).lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .frame(minHeight: 26)
        .background(Capsule().fill(MB.brassWash))
        .overlay(Capsule().strokeBorder(MB.brassWashEdge, lineWidth: MB.Stroke.hair))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// The stamp that lands on a deal; plays its haptic and sound when it appears unless they are nil.
struct MBSeal: View {
    enum Tone { case gold, alarm }

    let text: String
    var tone: Tone = .gold
    var feel: MBFeel? = .sealThud
    var cue: MBSoundCue? = .stamp

    var body: some View {
        let alarm = tone == .alarm
        HStack(spacing: 6) {
            ZStack {
                Circle().fill(alarm ? MB.alarm : MB.brassInk)
                MBIconView(.check, size: 11, color: alarm ? MB.alarmInk : MB.brassPale)
            }
            .frame(width: 18, height: 18)
            Text(text).mbText(.overline, color: alarm ? MB.alarmInk : MB.brassInk).lineLimit(1)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 12)
        .frame(minHeight: 28)
        .background(Capsule().fill(alarm ? MB.alarmLo : MB.litBrass))
        .overlay {
            if alarm { Capsule().strokeBorder(MB.alarm, lineWidth: 1.5) }
        }
        .padding(2.5)
        .background(Capsule().fill(MB.ground.opacity(0.9)))
        .shadow(color: Color.black.opacity(0.4), radius: 6, x: 0, y: 6)
        .onAppear {
            if let feel { MBHaptics.play(feel) }
            if let cue { MBSound.play(cue) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Seal: \(text)")
    }
}

/// A count in a red capsule; it bumps when the count rises.
struct MBBadge: View {
    let count: Int
    @State private var bumps = 0
    @Environment(\.mbMotion) private var motion

    private struct Frame {
        var scale = 1.0
        var opacity = 1.0
    }

    var body: some View {
        let reduce = motion.reduceMotion
        Text(count > 9 ? "9+" : "\(count)")
            .mbSmallText(11, 800, MB.lossInk)
            .padding(.horizontal, 5)
            .frame(minWidth: 20, minHeight: 15)
            .background(Capsule().fill(MB.loss))
            .padding(2)
            .background(Capsule().fill(MB.ground))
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

/// A small gold dot that marks something new.
struct MBNewDot: View {
    @State private var settled = false

    var body: some View {
        Circle()
            .fill(MB.brassHi)
            .frame(width: 6, height: 6)
            .scaleEffect(settled ? 1.0 : 1.4)
            .onAppear { withAnimation(MBMotion.enter) { settled = true } }
            .accessibilityLabel("New")
    }
}
