import SwiftUI
import Countries

enum BankMetrics {
    static let rise: CGFloat = 36
    static let figureSize: CGFloat = 48
    static let curve: CGFloat = 88
    static let circle: CGFloat = 52
    static let headingSize: CGFloat = 18
    static let rowHeight: CGFloat = 58
    static let fillBelow: CGFloat = 900
    static let readable: CGFloat = 560
}

struct BankPage<Hero: View, Sheet: View>: View {
    var active: Bool
    var flush = false
    @ViewBuilder var hero: () -> Hero
    @ViewBuilder var sheet: () -> Sheet

    @State private var scrolling = false
    @State private var position = ScrollPosition(edge: .top)
    @State private var raised = false
    @Environment(\.mbTabTopTap) private var topTap
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(spacing: flush ? -MBAppLook.bankSheet.radii.card : 0) {
                top
                BankSheet(content: sheet)
                    .offset(y: raised || reduceMotion ? 0 : BankMetrics.rise)
            }
        }
        .scrollIndicators(.hidden)
        .defaultScrollAnchor(.top)
        .scrollPosition($position)
        .onChange(of: topTap) { _, _ in withAnimation(MBMotion.enter) { position.scrollTo(edge: .top) } }
        .onScrollPhaseChange { _, phase in scrolling = phase.isScrolling }
        .environment(\.mbScrolling, scrolling)
        .preference(key: MBBarBackingKey.self, value: active ? MBAppLook.bankSheet.ground : nil)
        .onAppear { if active { raise() } }
        .onChange(of: active) { _, now in
            if now { raise() } else { raised = false }
        }
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) { hero() }
            .padding(.horizontal, MB.Space.page)
            .padding(.top, MB.Space.xs)
            .padding(.bottom, flush ? 0 : MB.Space.l)
            .frame(maxWidth: BankMetrics.readable, alignment: .leading)
            .frame(maxWidth: .infinity)
    }

    private func raise() {
        withAnimation(MBMotion.enter) { raised = true }
    }
}

private struct BankSheet<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) { content() }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.l)
            .frame(maxWidth: BankMetrics.readable, alignment: .leading)
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                UnevenRoundedRectangle(topLeadingRadius: MBAppLook.bankSheet.radii.card, topTrailingRadius: MBAppLook.bankSheet.radii.card, style: .continuous)
                    .fill(MBAppLook.bankSheet.ground)
                    .padding(.bottom, -BankMetrics.fillBelow)
            }
            .mbPhoneStyle(.bankSheet)
    }
}

struct BankSection<Content: View, Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                BankHeading(text: title)
                Spacer(minLength: MB.Space.s)
                trailing()
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension BankSection where Trailing == EmptyView {
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

struct BankHeading: View {
    var text: String
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Text(text)
            .font(MBFont.custom(size: BankMetrics.headingSize, weight: 700, figure: false, relativeTo: .headline, type: type, family: palette.fonts.title))
            .foregroundStyle(MBInk(MB.ink))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

struct BankBigFigure: View {
    var amount: Double
    var currency: Currency
    var signed = false
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.mbPalette) private var palette

    private func parts(_ value: Double) -> MBMoneyParts {
        MBMoneyFormat.parts(value, currency: currency, signed: signed, short: false)
    }

    var body: some View {
        MBCountUp(value: amount) { (v: Double) in
            Text(parts(v).text)
                .font(MBFont.custom(size: BankMetrics.figureSize, weight: 600, figure: true, relativeTo: .largeTitle, type: type, family: palette.fonts.figure))
                .foregroundStyle(MBInk(MB.ink))
                .lineLimit(1)
                .minimumScaleFactor(0.3)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(parts(amount).spoken)
    }
}

enum BankCurveShape {
    static func points(_ values: [Double], size: CGSize) -> [CGPoint] {
        guard values.count >= 2 else { return [] }
        let low: Double = values.min() ?? 0
        let high: Double = values.max() ?? 1
        let span: Double = max(high - low, abs(high) * 0.002, 1)
        let step: CGFloat = size.width / CGFloat(values.count - 1)
        return values.enumerated().map { (i: Int, v: Double) -> CGPoint in
            CGPoint(x: step * CGFloat(i), y: size.height * (0.9 - 0.8 * CGFloat((v - low) / span)))
        }
    }

    static func line(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for (from, to) in zip(points, points.dropFirst()) {
            let middle: CGFloat = (from.x + to.x) / 2
            path.addCurve(to: to, control1: CGPoint(x: middle, y: from.y), control2: CGPoint(x: middle, y: to.y))
        }
        return path
    }
}

struct BankCurve: View {
    var points: [Double]
    var texts: [String]
    @Binding var selection: Int?
    @State private var width: CGFloat = 0

    var body: some View {
        Canvas { (ctx: inout GraphicsContext, size: CGSize) in
            let dots: [CGPoint] = BankCurveShape.points(points, size: size)
            guard let last = dots.last else {
                ctx.fill(Path(CGRect(x: 0, y: size.height - 1, width: size.width, height: 1)), with: .color(MBAppLook.bank.surface))
                return
            }
            let line: Path = BankCurveShape.line(dots)
            var area: Path = line
            area.addLine(to: CGPoint(x: last.x, y: size.height))
            area.addLine(to: CGPoint(x: 0, y: size.height))
            area.closeSubpath()
            ctx.fill(area, with: .color(MBAppLook.bank.surface))
            ctx.stroke(line, with: .color(MBAppLook.bank.accent), lineWidth: MB.Stroke.rim)
            if let picked = selection, dots.indices.contains(picked) {
                let dot = CGRect(x: min(max(dots[picked].x - 4, 0), size.width - 8), y: dots[picked].y - 4, width: 8, height: 8)
                ctx.fill(Path(ellipseIn: dot), with: .color(MBAppLook.bank.ink))
            }
        }
        .frame(height: BankMetrics.curve)
        .onGeometryChange(for: CGFloat.self) { (g: GeometryProxy) -> CGFloat in g.size.width } action: { (w: CGFloat) in width = w }
        .contentShape(Rectangle())
        .mbHorizontalDrag(onMove: scrub, onEnd: { selection = nil })
        .overlay {
            if points.count < 2 { Text("Your chart starts tomorrow").mbText(.caption, color: MB.inkSoft) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Balance chart")
        .accessibilityValue(selection.flatMap { (i: Int) -> String? in texts.indices.contains(i) ? texts[i] : nil } ?? texts.last ?? "")
        .accessibilityAdjustableAction { (direction: AccessibilityAdjustmentDirection) in step(direction) }
        .accessibilityIdentifier("bank-chart")
    }

    private func scrub(_ x: CGFloat) {
        guard points.count >= 2, width > 0 else { return }
        let i: Int = min(max(Int((x / width * CGFloat(points.count - 1)).rounded()), 0), points.count - 1)
        guard selection != i else { return }
        MBHaptics.play(.tick)
        selection = i
    }

    private func step(_ direction: AccessibilityAdjustmentDirection) {
        guard !points.isEmpty else { return }
        let now: Int = selection ?? points.count - 1
        switch direction {
        case .increment: selection = min(now + 1, points.count - 1)
        case .decrement: selection = max(now - 1, 0)
        @unknown default: break
        }
    }
}

struct BankShortcuts: View {
    var items: [MBShortcut]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.s))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
        layout {
            ForEach(items) { (item: MBShortcut) in button(item) }
        }
    }

    private func button(_ item: MBShortcut) -> some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: MB.Space.l)) : AnyLayout(VStackLayout(spacing: MB.Space.snug))
        return Button {
            MBHaptics.play(.tick)
            item.action()
        } label: {
            layout {
                MBIconView(item.icon, size: MB.Icon.l, color: MBAppLook.bank.ink)
                    .frame(width: BankMetrics.circle, height: BankMetrics.circle)
                    .background(Circle().fill(MBAppLook.bank.well))
                    .overlay(Circle().strokeBorder(MBAppLook.bank.edge, lineWidth: MB.Stroke.hair))
                Text(item.title).mbText(.caption, color: MB.ink).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: type.isAccessibilitySize ? .leading : .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .coachAnchor(.bankTaxTab, enabled: item.id == "bank-tab-Tax")
        .accessibilityLabel(item.title)
        .accessibilityIdentifier(item.id)
    }
}
