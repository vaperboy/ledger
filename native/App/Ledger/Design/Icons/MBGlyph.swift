import Foundation

/// Drawn icon paths on a 24-unit grid, read by `SVGPathData`; stroked round-capped like SF Symbols light.
enum MBGlyph {
    static let ledgerMark = "M7 3.5 V17.5 C7 18.83 7.67 19.5 9 19.5 H21"
    static let rocket = "M12 3 C14.8 5 16.3 8.2 16.3 11.8 L14.8 16 H9.2 L7.7 11.8 C7.7 8.2 9.2 5 12 3 Z M12 8.3 A1.7 1.7 0 1 0 12 11.7 A1.7 1.7 0 1 0 12 8.3 M9.2 16 L7.5 19.5 L12 18 L16.5 19.5 L14.8 16"
    static let coin = "M11 4 A6 8 0 1 0 11 20 A6 8 0 1 0 11 4 M11 4 H13 A6 8 0 0 1 13 20 H11 M11 8.5 V15.5"
    static let coinIn = "M12 3 A3 3 0 1 0 12 9 A3 3 0 1 0 12 3 M12 11 V16 M9.5 13.5 L12 16 L14.5 13.5 M4 15 V20 H20 V15"
    static let coinOut = "M12 3 A3 3 0 1 0 12 9 A3 3 0 1 0 12 3 M12 16 V11 M9.5 13.5 L12 11 L14.5 13.5 M4 15 V20 H20 V15"
    static let crest = "M12 3 L19.5 5.5 V11 C19.5 15.8 16.4 19.3 12 21 C7.6 19.3 4.5 15.8 4.5 11 V5.5 Z"
    static let gavel = "M5 20 H13 M9 20 V15 M6 9 L12 3 L16 7 L10 13 Z M14 9 L19 14"
    static let scales = "M12 4 V20 M8 20 H16 M5 7 H19 M5 7 L2.5 13 M5 7 L7.5 13 M2.5 13 C3 15.5 7 15.5 7.5 13 Z M19 7 L16.5 13 M19 7 L21.5 13 M16.5 13 C17 15.5 21 15.5 21.5 13 Z"
    static let ballotBox = "M4 12 H20 V20 H4 Z M8 12 L6 5 H18 L16 12 M10 8 H14"
    static let podium = "M3 20 H21 M8 20 V12 H16 V20 M12 12 V6 M12 6 L16 8 L12 10"
    static let dome = "M4 20 H20 M6 20 V11 M10 20 V11 M14 20 V11 M18 20 V11 M3 11 H21 L12 4 Z"
    static let boardTable = "M8 8 H16 A2 2 0 0 1 18 10 V14 A2 2 0 0 1 16 16 H8 A2 2 0 0 1 6 14 V10 A2 2 0 0 1 8 8 Z M9 3.7 A1.3 1.3 0 1 0 9 6.3 A1.3 1.3 0 1 0 9 3.7 M15 3.7 A1.3 1.3 0 1 0 15 6.3 A1.3 1.3 0 1 0 15 3.7 M9 17.7 A1.3 1.3 0 1 0 9 20.3 A1.3 1.3 0 1 0 9 17.7 M15 17.7 A1.3 1.3 0 1 0 15 20.3 A1.3 1.3 0 1 0 15 17.7 M3.5 10.7 A1.3 1.3 0 1 0 3.5 13.3 A1.3 1.3 0 1 0 3.5 10.7 M20.5 10.7 A1.3 1.3 0 1 0 20.5 13.3 A1.3 1.3 0 1 0 20.5 10.7"
    static let handshake = "M2.5 9 L6.5 7 L10 10.5 M21.5 9 L17.5 7 L12.5 8.5 L9.5 11.5 C8.8 12.2 9.8 13.6 10.8 13 L13 11.5 M6.5 7 V14.5 L11 18.5 C11.7 19.1 12.8 18.6 12.6 17.7 M17.5 7 V14.5 L13.5 18"
    static let stamp = "M9 3.5 H15 V7 C15 9 13.5 9.5 13.5 11 H10.5 C10.5 9.5 9 9 9 7 Z M5 11 H19 V15 H5 Z M5 18.5 H19"
    static let till = "M4 11 H20 V20 H4 Z M6 11 V7 H14 V11 M15 11 V5 H19 V11 M7 14 H9 M11 14 H13 M15 14 H17 M7 17 H17"
    static let forSale = "M6 21 V4 M6 5 H19 M9 5 V8 M16 5 V8 M8 8 H18 V15 H8 Z M11 11.5 H15"
    static let lockedScreen = "M3 4.5 H21 V16 H3 Z M9 20 H15 M12 16 V20 M10 9.5 V8.5 A2 2 0 0 1 14 8.5 V9.5 M9 9.5 H15 V13.5 H9 Z"
    static let tornPaper = "M5 3 H11 L10 7 L12 10 L10.5 14 L12 18 L11 21 H5 Z M14 3 H19 V21 H15 L16 18 L14.5 14 L16 10 L14 7 Z"
    static let licence = "M10.5 15 H3.5 V4 H20.5 V15 H18.5 M7 8 H17 M7 11 H11 M14.5 11.5 A2.5 2.5 0 1 0 14.5 16.5 A2.5 2.5 0 1 0 14.5 11.5 M13 16 L12 21 L14.5 19.5 L17 21 L16 16"
    static let chartDown = "M4 6 L9 12 L13 9 L20 18 M15 18 H20 V13"
    static let factory = "M3 20 V11 L8 14 V11 L13 14 V11 L18 14 V4 H21 V20 Z M7 17 H9 M12 17 H14 M16 17 H18"
    static let emptyTray = "M3 13 L6 6 H18 L21 13 V19 H3 Z M3 13 H8.5 L10 15.5 H14 L15.5 13 H21"
    static let brokenLink = "M10 14 L7.5 16.5 A3.2 3.2 0 0 1 3 12 L5.5 9.5 M14 10 L16.5 7.5 A3.2 3.2 0 0 1 21 12 L18.5 14.5 M8 6 L9 3.5 M5 7.5 L3 6 M16 18 L15 20.5 M19 16.5 L21 18"
    static let emptySearch = "M10.5 4 A6.5 6.5 0 1 0 10.5 17 A6.5 6.5 0 1 0 10.5 4 M15.3 15.3 L20.5 20.5"
}
