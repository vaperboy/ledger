import SwiftUI
import Businesses

struct LogoTile: View {
    var logoID: String
    var tradeID: String
    var hue: String
    var mark: String
    var size: CGFloat
    var still: Bool = false

    private var inner: CGFloat { size * 0.8 }

    static func drawn(logoID: String, tradeID: String) -> String {
        LogoCatalogue.logo(logoID) == nil ? LogoCatalogue.fitting(family: EmblemCatalog.trades[tradeID]?.2 ?? "") : logoID
    }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(Color(hex: CompanyCrest.plateHex))
            .frame(width: size, height: size)
            .overlay { art }
            .accessibilityHidden(true)
    }

    @ViewBuilder private var art: some View {
        if let key = TradeArt.logo(Self.drawn(logoID: logoID, tradeID: tradeID)) {
            if still {
                PictureContain(source: MBArt.source(key), side: inner, still: true)
            } else {
                ReadyPicture(source: MBArt.source(key), side: inner)
            }
        }
    }
}
