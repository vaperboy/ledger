import Observation

@MainActor @Observable
final class TabStack {
    var routes: [NavRoute] = []

    static func everyTab() -> [AppTab: TabStack] {
        var made: [AppTab: TabStack] = [:]
        for tab in AppTab.allCases { made[tab] = TabStack() }
        return made
    }
}
