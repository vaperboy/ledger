import SwiftUI

struct PersonCutout: View {
    var key: MBArtKey
    var name: String
    var height: CGFloat = 240
    var leaving = false

    var body: some View {
        MBArt(key, contentMode: .fit)
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.75), .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .saturation(leaving ? 0 : 1)
            .accessibilityElement()
            .accessibilityLabel(name)
            .accessibilityAddTraits(.isImage)
    }
}
