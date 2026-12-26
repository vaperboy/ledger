import SwiftUI

extension CompanyPalette {
    var appLook: MBAppLook {
        var look: MBAppLook = .profile
        look.id = "company"
        look.ground = Color(hex: ground)
        look.surface = Color(hex: EmblemCatalog.mix(ground, LookContrast.white, 0.08))
        look.raised = Color(hex: EmblemCatalog.mix(ground, LookContrast.white, 0.05))
        look.well = Color(hex: EmblemCatalog.mix(ground, LookContrast.white, 0.11))
        look.hair = Color(hex: EmblemCatalog.mix(ground, LookContrast.white, 0.16))
        look.edge = Color(hex: EmblemCatalog.mix(ground, LookContrast.white, 0.24))
        look.track = Color(hex: EmblemCatalog.mix(ground, LookContrast.white, 0.16))
        look.inkSoft = Color(hex: 0xD5D9E4)
        look.accent = Color(hex: accent)
        look.onAccent = Color(hex: accentInk)
        look.gain = Color(hex: gain)
        look.loss = Color(hex: loss)
        look.barTint = Color(hex: accent)
        look.selected = Color(hex: EmblemCatalog.mix(ground, LookContrast.white, 0.16))
        return look
    }
}

struct CompanyHeaderGround: View {
    var face: CompanyFace
    var dimmed: Bool
    var lifted: CGFloat = 0

    var body: some View {
        let p: CompanyPalette = CompanyPalette.of(hue: face.hue, tradeID: face.tradeID)
        ZStack(alignment: .top) {
            Color(hex: p.ground)
            ZStack {
                Color(hex: p.bottom)
                CompanyBackdrop(backdropID: face.backdropID, tradeID: face.tradeID)
                    .saturation(dimmed ? 0 : 1)
                shade(p)
            }
            .frame(height: 360)
            .clipped()
            .offset(y: -max(0, lifted))
            .opacity(max(0, 1 - max(0, lifted) / 200))
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func shade(_ p: CompanyPalette) -> some View {
        LinearGradient(stops: [.init(color: Color(hex: LookContrast.ground, opacity: 0.66), location: 0),
                               .init(color: Color(hex: LookContrast.ground, opacity: 0.4), location: 0.22),
                               .init(color: Color(hex: p.ground, opacity: 0.7), location: 0.42),
                               .init(color: Color(hex: p.ground, opacity: 0.82), location: 0.66),
                               .init(color: Color(hex: p.ground), location: 1)], startPoint: .top, endPoint: .bottom)
    }
}

struct CompanyTitle: View {
    var face: CompanyFace
    var standing: CompanyStanding? = nil
    var shortage: String? = nil
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
            : AnyLayout(HStackLayout(alignment: .center, spacing: MB.Space.m))
        layout {
            LogoTile(logoID: face.logoID, tradeID: face.tradeID, hue: face.hue, mark: face.mark, size: 64)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(face.name)
                    .mbText(.pageTitle, color: MB.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Text(face.detail).mbText(.caption, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                if let standing, standing.isKnown {
                    MBStatusPill(text: shortage ?? standing.word, state: shortage == nil ? standing.pillState : .tight)
                        .background(Capsule().fill(Color(hex: LookContrast.ground, opacity: 0.72)))
                        .accessibilityIdentifier("company-status")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CompanyPartsBar: View {
    var parts: [(id: String, title: String)]
    var selected: String
    var identifier: (String) -> String = { "company-tab-" + $0 }
    var follow: MBPageProgress
    var pick: (String) -> Void
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbAccent) private var accent

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: MB.Space.xs))
            : AnyLayout(HStackLayout(spacing: MB.Space.xs))
        layout {
            ForEach(parts, id: \.id) { (part: (id: String, title: String)) in button(part) }
        }
        .mbTabHighlight(pages: parts.map { $0.id }, selected: selected, progress: follow) {
            RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(accent.color)
        }
        .padding(MB.Space.xs)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(Color(hex: LookContrast.ground, opacity: 0.55)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Company sections")
    }

    private func button(_ part: (id: String, title: String)) -> some View {
        CompanyPartButton(title: part.title, isOn: part.id == selected, filled: false) { pick(part.id) }
            .accessibilityIdentifier(identifier(part.id))
            .mbTabMarked(part.id)
    }
}

struct CompanyPartButton: View {
    var title: String
    var isOn: Bool
    var filled = true
    var action: () -> Void
    @Environment(\.mbAccent) private var accent

    var body: some View {
        Button {
            MBHaptics.play(.select)
            action()
        } label: {
            Text(title)
                .mbText(.button, color: isOn ? accent.ink : MB.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(isOn && filled ? accent.color : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Text(title) }
    }
}

struct CompanyAlertCard<Buttons: View>: View {
    var text: String
    var detail: String = ""
    @ViewBuilder var buttons: () -> Buttons
    @Environment(\.mbAccent) private var accent

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.m) {
                words.frame(minWidth: 150, maxWidth: .infinity, alignment: .leading)
                buttons()
            }
            VStack(alignment: .leading, spacing: MB.Space.m) {
                words
                buttons()
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(accent.color))
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(text).mbText(.name, color: accent.ink).fixedSize(horizontal: false, vertical: true)
            if !detail.isEmpty { Text(detail).mbText(.caption, color: accent.ink).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

struct CompanyAlertButtonStyle: ButtonStyle {
    var filled: Bool = true
    @Environment(\.mbAccent) private var accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .mbText(.button, color: filled ? MB.ink : accent.ink)
            .padding(.horizontal, MB.Space.l)
            .frame(minHeight: MB.Space.touch)
            .background(Capsule().fill(filled ? accent.ink : Color.clear))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .mbPressSource(configuration.isPressed, radius: MB.Radius.stage)
    }
}

struct CompanyBars: View {
    var title: String
    var total: String
    var values: [Double]
    var labels: [String]
    var spoken: String
    var figures: [String] = []
    @Environment(\.mbAccent) private var accent
    @Environment(\.mbPalette) private var palette

    static let height: CGFloat = 72

    private var peak: Double { max(values.map { (v: Double) -> Double in abs(v) }.max() ?? 0, 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(total).mbText(.body, color: MB.inkSoft).monospacedDigit()
            }
            bars
            HStack(spacing: MB.Space.xs) {
                ForEach(Array(labels.enumerated()), id: \.offset) { (_: Int, label: String) in
                    Text(label).mbText(.caption, color: MB.inkSoft).lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: .infinity)
                }
            }
            if figures.count == values.count && !figures.isEmpty {
                HStack(spacing: MB.Space.xs) {
                    ForEach(Array(figures.enumerated()), id: \.offset) { (_: Int, figure: String) in
                        Text(figure).mbText(.micro, color: MB.inkSoft).monospacedDigit().lineLimit(1).minimumScaleFactor(0.4).frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(MB.Space.m)
        .background(RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous).fill(palette.surface))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var bars: some View {
        HStack(alignment: .bottom, spacing: MB.Space.xs) {
            ForEach(Array(values.enumerated()), id: \.offset) { (_: Int, value: Double) in bar(value) }
        }
        .frame(height: Self.height, alignment: .bottom)
    }

    private func bar(_ value: Double) -> some View {
        RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous)
            .fill(value < 0 ? MB.loss : accent.color)
            .frame(height: max(3, Self.height * CGFloat(abs(value) / peak)))
            .frame(maxWidth: .infinity)
    }
}

struct CompanyTileFace: View {
    var icon: MBIcon
    var title: String
    var state: String
    var warning: Bool
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.stage, style: .continuous)
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            MBIconView(icon, size: MB.Icon.m, color: accent.color)
            Text(title).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            if !state.isEmpty {
                Text(state).mbText(.caption, color: warning ? MB.loss : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, minHeight: 92, maxHeight: .infinity, alignment: .topLeading)
        .background(shape.fill(palette.surface))
        .overlay(shape.strokeBorder(warning ? palette.look.loss : Color.clear, lineWidth: 2))
        .overlay(alignment: .topTrailing) {
            if warning {
                Circle().fill(palette.look.loss).frame(width: MB.Space.s, height: MB.Space.s).padding(MB.Space.m).accessibilityHidden(true)
            }
        }
        .contentShape(shape)
    }
}
