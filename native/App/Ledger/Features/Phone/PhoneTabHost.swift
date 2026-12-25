import SwiftUI
import GameCore

@Observable final class PhoneTabSelection {
    var tab: PhoneTab {
        didSet { if tab != linked { linked = nil } }
    }
    private(set) var linked: PhoneTab?
    var marketMode: MarketMode = .browse
    var boardScope: LeaderboardScope = .global
    var boardFriends = false

    init(_ tab: PhoneTab) { self.tab = tab }

    convenience init(app: PhoneApp, tab: PhoneTab?, memory: [String: String]) {
        let key: String = "phone." + app.rawValue
        self.init(tab ?? memory[key + ".tab"].flatMap { PhoneTab(rawValue: $0) } ?? app.tabs[0])
        marketMode = memory[key + ".mode"].flatMap { MarketMode(rawValue: $0) } ?? marketMode
        boardScope = memory[key + ".scope"].flatMap { LeaderboardScope(rawValue: $0) } ?? boardScope
        linked = tab
    }

    var stepsBackToInbox: Bool { tab == .news && linked != .news }

    func memory(_ app: PhoneApp) -> [String: String] {
        let key: String = "phone." + app.rawValue
        return [key + ".tab": tab.rawValue, key + ".mode": marketMode.rawValue, key + ".scope": boardScope.rawValue]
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

    init(app: PhoneApp, tab: PhoneTab?, memory: [String: String]) {
        self.app = app
        _selection = State(initialValue: PhoneTabSelection(app: app, tab: tab, memory: memory))
    }

    var body: some View {
        page(selection.tab)
            .id(pageKey)
            .transition(.opacity)
            .animation(MBMotion.fade, value: pageKey)
            .environment(selection)
            .onAppear { take() }
            .onChange(of: selection.memory(app), initial: true) { _, now in store.dayMemory.merge(now) { _, new in new } }
            .onChange(of: store.appRequest) { _, _ in take() }
    }

    private var pageKey: PhoneTab { selection.tab == .auctions ? .buy : selection.tab }

    @ViewBuilder private func page(_ tab: PhoneTab) -> some View {
        switch tab {
        case .buy, .auctions: AppleGate(feature: "the marketplace", openToGuests: true) { MarketplaceApp() }
        case .board: AppleGate(feature: "the rankings") { RankingsApp() }
        case .reviews: CompetitionApp()
        case .inbox: InboxView()
        case .news: NewsView()
        }
    }

    private func take() {
        if app == .marketplace, let mode = store.takeMarketModeRequest() {
            selection.tab = .buy
            selection.marketMode = mode
            return
        }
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
