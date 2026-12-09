public enum HoldingsError: Error, Equatable, Sendable {
    case alreadyHeld(AssetRef)
    case unknownAsset(AssetRef)
}
