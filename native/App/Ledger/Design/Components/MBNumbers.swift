import SwiftUI
import Countries

extension BinaryInteger {
    var whole: String { NumberStyle.home.whole(self) }
}

extension Double {
    var whole: String { NumberStyle.home.number(self) }
    var oneDecimal: String { NumberStyle.home.rating(self) }
    var spoken: String { NumberStyle.home.trimmed(self, 2) }
    var atMostOneDecimal: String { NumberStyle.home.trimmed(self, 1) }
    var signedWhole: String { NumberStyle.home.number(self, signed: true) }
    var threeSignificant: String { formatted(.number.precision(.significantDigits(3)).locale(NumberStyle.home.locale)) }
}

struct CountryNumbers: ViewModifier {
    @Environment(GameStore.self) private var store

    func body(content: Content) -> some View {
        let _ = store.engine?.state.homeCountryCode
        content.environment(\.locale, NumberStyle.home.locale)
    }
}
