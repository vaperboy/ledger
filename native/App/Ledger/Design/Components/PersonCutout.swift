import SwiftUI

struct PersonCutout: View {
    var key: MBArtKey
    var name: String
    var height: CGFloat = 240
    var leaving = false

    var body: some View {
        MBArt(key, contentMode: .fit)
            .frame(width: height, height: height)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.22), .init(color: .black, location: 0.78), .init(color: .clear, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))
            .frame(maxWidth: .infinity)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14), .init(color: .black, location: 0.72), .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .saturation(leaving ? 0 : 1)
            .accessibilityElement()
            .accessibilityLabel(name)
            .accessibilityAddTraits(.isImage)
    }
}
