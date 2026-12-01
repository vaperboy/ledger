import SwiftUI

struct SeatPortrait: View {
    var personID: Int?
    var face: MBArtKey?
    var mood: Double?
    var size: MBPortrait.Size
    var name: String = ""
    @State private var arrived = false

    var body: some View {
        ZStack {
            if personID != nil {
                MBPortrait(face: face, name: name, mood: mood, size: size, label: name.isEmpty ? "Person" : name, state: arrived ? .new : .rest)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                Circle()
                    .strokeBorder(MB.hairStrong, style: StrokeStyle(lineWidth: MB.Stroke.rim, dash: [4, 4]))
                    .frame(width: size.rawValue, height: size.rawValue)
                    .overlay { MBIconView(.person, size: size.rawValue * 0.4, color: MB.inkFaint) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Vacant seat")
            }
        }
        .frame(width: size.rawValue, height: size.rawValue)
        .animation(MBMotion.enter, value: personID)
        .onChange(of: personID) { old, new in arrived = old == nil && new != nil }
    }
}

extension MBPortrait {
    static func vacant(size: Size) -> some View {
        SeatPortrait(personID: nil, face: nil, mood: nil, size: size)
    }
}
