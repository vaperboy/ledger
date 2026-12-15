import SwiftUI
import GameCore

@Observable final class PhoneTabSelection {
    var tab: PhoneTab
    var marketMode: MarketMode = .trade

    init(_ tab: PhoneTab) { self.tab = tab }

    func rank(_ t: PhoneTab) -> Int {
        switch t {
        case .auctions: return MarketSection.allCases.firstIndex(of: .auctions) ?? 0
        case .buy: return MarketSection.allCases.firstIndex(of: marketMode.section) ?? 0
        default: return t.app.tabs.firstIndex(of: t) ?? 0
        }
    }

    func open(_ section: MarketSection) {
        if let mode = section.mode {
            marketMode = mode
            tab = .buy
        } else {
            tab = .auctions
        }
    }
}

struct PhoneTabHost: View {
    let app: PhoneApp
    @Environment(GameStore.self) var store
    @State private var selection: PhoneTabSelection

    init(app: PhoneApp, tab: PhoneTab?) {
        self.app = app
        _selection = State(initialValue: PhoneTabSelection(tab ?? app.tabs[0]))
    }

    var body: some View {
        MBSlideStage(selection: selection.tab, rank: { (t: PhoneTab) -> Int in selection.rank(t) }) { (t: PhoneTab) in
            page(t)
        }
            .environment(selection)
            .onAppear { take() }
            .onChange(of: store.appRequest) { _, _ in take() }
    }

    @ViewBuilder private func page(_ tab: PhoneTab) -> some View {
        switch tab {
        case .buy: AppleGate(feature: "the marketplace") { MarketplaceApp() }
        case .auctions: LevelGuard(feature: .auctions) { AppleGate(feature: "auctions") { AuctionsApp() } }
        case .board: AppleGate(feature: "the rankings") { RankingsApp() }
        case .reviews: CompetitionApp()
        case .inbox: InboxView()
        case .news: NewsView()
        }
    }

    private func take() {
        guard let request = store.appRequest, let tab = PhoneTab.requested(by: request), tab.app == app, tab != selection.tab else { return }
        selection.tab = tab
    }
}

struct PhoneTabBar: View {
    @Environment(GameStore.self) var store
    @Environment(PhoneTabSelection.self) private var selection

    private var shown: [PhoneTab] {
        guard let e = store.engine else { return [selection.tab] }
        return selection.tab.app.tabs.filter { (t: PhoneTab) -> Bool in t == selection.tab || t.visibility(e) == .open }
    }

    var body: some View {
        let tabs: [PhoneTab] = shown
        if tabs.count > 1 {
            MBSegmented(selection: Binding(get: { selection.tab }, set: { selection.tab = $0 }), items: tabs,
                        title: { (t: PhoneTab) -> String in t.title }, style: .tabs, label: selection.tab.app.title + " sections",
                        identifier: { (t: PhoneTab) -> String in "phone-tab-" + t.title })
                .padding(.horizontal, MB.Space.page)
        }
    }
}
