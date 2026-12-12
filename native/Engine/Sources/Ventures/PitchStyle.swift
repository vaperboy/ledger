public enum PitchStyle: String, Codable, CaseIterable, Sendable {
    case writtenPage, sampleBox, videoAndSamples, launchEvent

    public var name: String {
        switch self {
        case .writtenPage: return "Written page"
        case .sampleBox: return "Sample box"
        case .videoAndSamples: return "Video and samples"
        case .launchEvent: return "Launch event"
        }
    }

    public var summary: String {
        switch self {
        case .writtenPage: return "Words and photos on one page."
        case .sampleBox: return "Backers get a box of samples to try."
        case .videoAndSamples: return "A short film and samples sent out."
        case .launchEvent: return "A launch party with press and samples."
        }
    }

    public var looks: String {
        switch self {
        case .writtenPage: return "Looks plain"
        case .sampleBox: return "Looks inviting"
        case .videoAndSamples: return "Looks strong"
        case .launchEvent: return "Looks very strong"
        }
    }

    public var samplesCost: Double {
        switch self {
        case .writtenPage: return 300
        case .sampleBox: return 1_500
        case .videoAndSamples: return 3_000
        case .launchEvent: return 8_000
        }
    }

    public var marketingCost: Double {
        switch self {
        case .writtenPage: return 700
        case .sampleBox: return 1_500
        case .videoAndSamples: return 5_000
        case .launchEvent: return 17_000
        }
    }

    public var appeal: Double {
        switch self {
        case .writtenPage: return 1.0
        case .sampleBox: return 1.4
        case .videoAndSamples: return 1.9
        case .launchEvent: return 2.6
        }
    }

    public var totalCost: Double { samplesCost + marketingCost }
}
