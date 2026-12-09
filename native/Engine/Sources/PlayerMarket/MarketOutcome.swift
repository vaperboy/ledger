public struct MarketOutcome: Equatable, Sendable {
    public var state: MarketState
    public var effects: [MarketEffect]
    public var listingID: Int?

    public init(state: MarketState, effects: [MarketEffect] = [], listingID: Int? = nil) {
        self.state = state
        self.effects = effects
        self.listingID = listingID
    }
}
