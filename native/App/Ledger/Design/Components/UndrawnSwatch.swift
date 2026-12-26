import SwiftUI

struct UndrawnSwatch: View {
    let colors: [UInt32]
    let size: CGFloat

    var body: some View {
        let first: Color = colors.first.map { Color(hex: $0) } ?? MB.inkFaint
        let second: Color = colors.dropFirst().first.map { Color(hex: $0) } ?? first
        ZStack {
            Circle().fill(LinearGradient(stops: [.init(color: first, location: 0.5), .init(color: second, location: 0.5)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().strokeBorder(MBInk(MB.hairStrong), lineWidth: MB.Stroke.rim)
        }
        .frame(width: size * 0.64, height: size * 0.64)
        .frame(width: size, height: size)
    }
}
