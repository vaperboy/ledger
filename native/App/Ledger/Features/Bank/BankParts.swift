import SwiftUI
import Countries

enum BankMetrics {
    static let rise: CGFloat = 36
    static let circle: CGFloat = 52
    static let figureSize: CGFloat = 50
    static let headingSize: CGFloat = 18
    static let rowHeight: CGFloat = 58
    static let fillBelow: CGFloat = 900
    static let readable: CGFloat = 560
}

struct BankPage<Hero: View, Sheet: View>: View {
    var active: Bool
    @ViewBuilder var hero: () -> Hero
    @ViewBuilder var sheet: () -> Sheet

    @State private var scrolling = false
    @State private var position = ScrollPosition(edge: .top)
    @State private var raised = false
    @Environment(\.mbTabTopTap) private var topTap
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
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
            .padding(.horizontal, MB.Space.xl)
            .padding(.top, MB.Space.s)
            .padding(.bottom, MB.Space.xl)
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
        VStack(alignment: .leading, spacing: MB.Space.xl) { content() }
            .padding(.horizontal, MB.Space.xl)
            .padding(.vertical, MB.Space.xl)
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

struct BankTabs: View {
    @Binding var selection: BankTab
    @Namespace private var space
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        Group {
            if type.isAccessibilitySize {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: MB.Space.s) {
                    ForEach(BankTab.allCases, id: \.self) { (t: BankTab) in button(t) }
                }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(BankTab.allCases, id: \.self) { (t: BankTab) in button(t) }
                }
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.s)
        .frame(maxWidth: BankMetrics.readable)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Bank")
    }

    private func button(_ tab: BankTab) -> some View {
        let on: Bool = tab == selection
        return Button {
            guard !on else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            withAnimation(reduceMotion ? nil : MBMotion.pill) { selection = tab }
        } label: {
            VStack(spacing: MB.Space.snug) {
                circle(tab, on: on)
                Text(tab.rawValue)
                    .mbText(on ? .bodyStrong : .body, color: on ? MB.ink : MB.inkSoft)
                    .multilineTextAlignment(.center)
                    .mbOneLine(shrinkTo: 0.7)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBScalePressStyle())
        .accessibilityLabel(tab.rawValue)
        .coachAnchor(tab == .tax ? .bankTaxTab : .bankAccountTab, enabled: tab == .tax || tab == .account)
        .accessibilityIdentifier("bank-tab-\(tab.rawValue)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func circle(_ tab: BankTab, on: Bool) -> some View {
        ZStack {
            Circle().fill(palette.well)
            Circle().strokeBorder(palette.edge, lineWidth: MB.Stroke.hair)
            if on {
                Circle().fill(accent.color)
                    .matchedGeometryEffect(id: "bank-tab-mark", in: space)
            }
            MBIconView(tab.icon, size: MB.Icon.l, color: on ? MB.brassInk : MB.ink)
        }
        .frame(width: BankMetrics.circle, height: BankMetrics.circle)
    }
}

extension BankTab {
    var icon: MBIcon {
        switch self {
        case .account: return .bank
        case .loans: return .coin
        case .tax: return .document
        case .statements: return .stats
        }
    }
}
