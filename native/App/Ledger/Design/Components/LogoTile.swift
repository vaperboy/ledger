import SwiftUI

struct LogoTile: View {
    var logoID: String
    var tradeID: String
    var hue: String
    var mark: String
    var size: CGFloat
    var still: Bool = false

    private var inner: CGFloat { size * 0.8 }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(Color(hex: CompanyCrest.plateHex))
            .frame(width: size, height: size)
            .overlay { art }
            .accessibilityHidden(true)
    }

    @ViewBuilder private var art: some View {
        if let key = TradeArt.logo(logoID) {
            PictureContain(source: MBArt.source(key), side: inner, still: still)
        } else if !hue.isEmpty || !mark.isEmpty {
            symbol
        } else if let source = MBArt.source(.file("trade." + tradeID)) {
            trade(source)
        } else {
            symbol
        }
    }

    @ViewBuilder private func trade(_ source: ArtSource) -> some View {
        if CompanyCrest.photoTrades.contains("trade." + tradeID) {
            PictureFill(source: source, still: still)
                .frame(width: inner, height: inner)
                .clipShape(RoundedRectangle(cornerRadius: inner * 0.22, style: .continuous))
        } else {
            PictureContain(source: source, side: inner, still: still)
        }
    }

    private var symbol: some View {
        let spec: EmblemSpec = BusinessEmblem.spec(tradeID: tradeID, hue: hue, mark: mark) ?? EmblemCatalog.trade(tradeID) ?? EmblemCatalog.neutral
        let palette: CompanyPalette = CompanyPalette.of(hue: hue, tradeID: tradeID)
        return MBSymbolView(spec.symbol, size: size * 0.46, weight: .semibold).foregroundStyle(Color(hex: palette.bottom))
    }
}
