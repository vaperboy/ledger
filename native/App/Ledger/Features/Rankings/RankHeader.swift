import SwiftUI
import GameCore

struct RankHeader: View {
    @Environment(GameStore.self) private var store
    @Environment(PhoneTabSelection.self) private var selection
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Namespace private var underline
    @DayKept("rankings.view") private var view: RankView = .nearby

    private var reviewsOpen: Bool {
        if selection.tab == .reviews { return true }
        guard let e = store.engine else { return false }
        return PhoneTab.reviews.visibility(e) == .open
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: MB.Space.s) {
                MBAppBack()
                Spacer(minLength: 0)
                MBAppTools(place: "Rankings")
            }
            .mbHeaderRow()
            tabs.padding(.horizontal, MB.Space.stageSide)
        }
        .padding(.bottom, MB.Space.xxs)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rankings sections")
    }

    private var shownScopes: [LeaderboardScope] {
        LeaderboardScope.allCases.filter { (s: LeaderboardScope) -> Bool in s != .friends || selection.boardFriends }
    }

    private var tabs: some View {
        HStack(spacing: MB.Space.s) {
            ForEach(RankView.allCases, id: \.self) { (v: RankView) in
                tab(v.rawValue, isOn: selection.tab != .reviews && view == v, identifier: "board-view-\(v.rawValue.lowercased())") {
                    view = v
                    selection.tab = .board
                }
            }
            if reviewsOpen {
                tab("Reviews", isOn: selection.tab == .reviews, identifier: "phone-tab-Reviews") { selection.tab = .reviews }
            }
        }
    }

    private func tab(_ title: String, isOn: Bool, identifier: String, action: @escaping () -> Void) -> some View {
        Button {
            guard !isOn else { return }
            MBHaptics.play(.select)
            MBSound.play(.select)
            withAnimation(reduceMotion ? MBMotion.fade : MBMotion.pill) { action() }
        } label: {
            Text(title)
                .mbText(.momentTitle)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .overlay(alignment: .bottom) {
                    if isOn {
                        Rectangle().fill(MBInk(MB.ink))
                            .frame(height: MB.Stroke.gauge)
                            .matchedGeometryEffect(id: "rank-underline", in: underline)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
