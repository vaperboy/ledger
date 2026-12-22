import SwiftUI

struct MBHairline: View {
    @Environment(\.mbPalette) private var palette

    var body: some View {
        Rectangle()
            .fill(palette.hair)
            .frame(height: MB.Stroke.hair)
            .accessibilityHidden(true)
    }
}
