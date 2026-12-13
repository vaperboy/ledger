import SwiftUI
import GameCore
import Countries
import Events
import Simulation

struct PopupLayer: View {
    @Environment(GameStore.self) var store

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .groupReviewPopup(store)
            .decisionPopup(store)
    }
}
