import SwiftUI

struct MBPortrait: View {
    enum Size: CGFloat {
        case xs = 24, s = 32, m = 48, l = 80, hero = 128
    }

    enum Ring {
        case mood, thinning(Double), none
    }

    enum State { case rest, leaving, new }

    private enum Source {
        case face(MBArtKey?)
        case look(AvatarLook)
        case manager(MBManagerMood, lively: Bool)
    }

    private let source: Source
    let name: String
    let mood: Double?
    let size: Size
    let label: String
    var ring: Ring = .mood
    var state: State = .rest
    var count: Int? = nil
    var onNotice: Bool = false

    @SwiftUI.State private var flashes = 0
    @SwiftUI.State private var noticeDim = false

    init(face: MBArtKey?, name: String = "", mood: Double?, size: Size, label: String, ring: Ring = .mood, state: State = .rest, count: Int? = nil, onNotice: Bool = false) {
        self.source = .face(face)
        self.name = name
        self.mood = mood
        self.size = size
        self.label = label
        self.ring = ring
        self.state = state
        self.count = count
        self.onNotice = onNotice
    }

    init(look: AvatarLook, mood: Double?, size: Size, label: String, ring: Ring = .mood, state: State = .rest, count: Int? = nil, onNotice: Bool = false) {
        self.source = .look(look)
        self.name = ""
        self.mood = mood
        self.size = size
        self.label = label
        self.ring = ring
        self.state = state
        self.count = count
        self.onNotice = onNotice
    }

    init(manager mood: MBManagerMood, lively: Bool = true, size: Size, ring: Ring = .none) {
        self.source = .manager(mood, lively: lively)
        self.name = MBManager.name
        self.mood = nil
        self.size = size
        self.label = MBManager.name + ", " + mood.word
        self.ring = ring
    }

    private var diameter: CGFloat { size.rawValue }
    private var faceDiameter: CGFloat { diameter - 2 * (MB.Stroke.rim + 3) }

    private var moodColor: Color {
        guard let mood else { return MB.hairStrong }
        if mood < 0.34 { return MB.loss }
        if mood < 0.67 { return MB.caution }
        return MB.gain
    }

    private var initials: String {
        let words = name.split(separator: " ").prefix(2)
        return words.compactMap { $0.first.map { String($0).uppercased() } }.joined()
    }

    private var moodWord: String? {
        guard let mood else { return nil }
        if mood < 0.34 { return "low" }
        if mood < 0.67 { return "fair" }
        return "good"
    }

    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        ZStack {
            face
                .frame(width: faceDiameter, height: faceDiameter)
                .background(MB.portraitWell)
                .clipShape(Circle())
                .saturation(state == .leaving ? 0 : 1)
            ringView
                .opacity(onNotice && noticeDim ? 0.35 : 1)
            Circle()
                .strokeBorder(palette.ink(MB.brassHi, accent), lineWidth: MB.Stroke.rim)
                .keyframeAnimator(initialValue: 0.0, trigger: flashes) { view, value in
                    view.opacity(value)
                } keyframes: { _ in
                    LinearKeyframe(1.0, duration: 0.2)
                    LinearKeyframe(0.0, duration: 0.4)
                }
        }
        .frame(width: diameter, height: diameter)
        .overlay(alignment: .bottomTrailing) {
            if let count {
                Text("+\(count)")
                    .mbText(.smallFigure, color: MB.ink)
                    .padding(4)
                    .background(Circle().fill(palette.isPhone ? palette.look.raised : MB.chromeTop))
            }
        }
        .opacity(state == .leaving ? 0.5 : 1)
        .onAppear {
            if state == .new { flashes += 1 }
            startNotice()
        }
        .onChange(of: onNotice) { _, _ in startNotice() }
        .onChange(of: state) { _, new in if new == .new { flashes += 1 } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(moodWord.map { "\(label), mood \($0)" } ?? label)
    }

    private func startNotice() {
        guard onNotice, MBAmbient.shared.loops else {
            noticeDim = false
            return
        }
        withAnimation(MBMotion.breathe(MBMotion.pulseCalm)) { noticeDim = true }
    }

    static func vacant(size: Size) -> some View {
        let d = size.rawValue
        return ZStack {
            Circle().fill(MBInk(MB.well))
            Circle().strokeBorder(MBInk(MB.hairStrong), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
            MBIconView(.personPlus, size: d * 0.4, color: MB.inkFaint)
        }
        .frame(width: d, height: d)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vacant seat")
    }

    @ViewBuilder
    private var face: some View {
        switch source {
        case .face(let key?):
            MBArt(key).brightness(0.12)
        case .face(nil):
            Group {
                if name.isEmpty {
                    MBIconView(.person, size: faceDiameter * 0.43, color: palette.ink(MB.inkSoft, accent))
                } else {
                    let mark = Text(initials).font(MBFont.fixed(size: faceDiameter * 0.38, weight: 600)).foregroundStyle(palette.ink(MB.inkSoft, accent))
                    Canvas { context, canvas in
                        context.draw(mark, at: CGPoint(x: canvas.width / 2, y: canvas.height / 2))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.well)
        case .look(let look):
            AvatarHead(look: look, size: faceDiameter)
        case .manager(let mood, let lively):
            MBManagerFigure(mood: mood, size: faceDiameter, lively: lively)
        }
    }

    @ViewBuilder
    private var ringView: some View {
        switch ring {
        case .none:
            EmptyView()
        case .thinning(let value):
            let v = value.isFinite ? max(0, min(1, value)) : 0
            ZStack {
                Circle().inset(by: MB.Stroke.rim / 2).stroke(palette.hair, lineWidth: MB.Stroke.rim)
                Circle()
                    .inset(by: MB.Stroke.rim / 2)
                    .trim(from: 0, to: v)
                    .stroke(palette.ink(v < 0.25 ? MB.caution : MB.brassHi, accent), style: StrokeStyle(lineWidth: MB.Stroke.rim, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        case .mood:
            ZStack {
                Circle().inset(by: MB.Stroke.rim / 2).stroke(palette.hair, lineWidth: MB.Stroke.rim)
                if let mood {
                    Circle()
                        .inset(by: MB.Stroke.rim / 2)
                        .trim(from: 0, to: max(0, min(1, mood)))
                        .stroke(palette.ink(moodColor, accent), style: StrokeStyle(lineWidth: MB.Stroke.rim, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                } else {
                    Circle().inset(by: MB.Stroke.rim / 2).stroke(palette.ink(MB.hairStrong, accent), lineWidth: MB.Stroke.rim)
                }
            }
        }
    }
}
