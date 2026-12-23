import SwiftUI
import GameCore

struct RankHeader: View {
    @Environment(GameStore.self) private var store
    @Environment(PhoneTabSelection.self) private var selection
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Namespace private var underline

    private var reviewsOpen: Bool {
        if selection.tab == .reviews { return true }
        guard let e = store.engine else { return false }
        return PhoneTab.reviews.visibility(e) == .open
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) {
                MBAppBack()
                Spacer(minLength: 0)
                tabs
                MBAppTools(place: "Rankings")
            }
            VStack(spacing: 0) {
                HStack(spacing: MB.Space.s) {
                    MBAppBack()
                    Spacer(minLength: 0)
                    MBAppTools(place: "Rankings")
                }
                ScrollView(.horizontal) { tabs }
                    .scrollIndicators(.hidden)
            }
        }
        .padding(.horizontal, MB.Space.stageSide)
        .padding(.top, MB.Space.snug)
        .padding(.bottom, MB.Space.xs)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rankings sections")
    }

    private var shownScopes: [LeaderboardScope] {
        LeaderboardScope.allCases.filter { (s: LeaderboardScope) -> Bool in s != .friends || selection.boardFriends }
    }

    private var tabs: some View {
        HStack(spacing: MB.Space.page) {
            if selection.tab == .reviews {
                tab("Board", isOn: false, identifier: "phone-tab-Board") { selection.tab = .board }
            } else {
                ForEach(shownScopes, id: \.self) { (s: LeaderboardScope) in
                    tab(s.title, isOn: selection.boardScope == s, identifier: "board-scope-\(s.rawValue)") { selection.boardScope = s }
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
                .fixedSize()
                .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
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
