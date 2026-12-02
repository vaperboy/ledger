import SwiftUI
import GameCore
import Businesses
import Simulation

struct UnlockPrompt: Identifiable, Equatable {
    var id: String
    var companyID: Int
    var featureID: String
    var title: String
    var line: String
    var target: String
}
