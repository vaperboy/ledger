import SwiftUI

struct NameFit: Equatable {
    var size: CGFloat
    var lines: Int

    static func fit(width: CGFloat, base: CGFloat, floor: CGFloat, measure: (CGFloat) -> CGFloat) -> NameFit {
        var size: CGFloat = base
        while size > floor && measure(size) > width { size = max(floor, size - 0.5) }
        return NameFit(size: size, lines: measure(size) > width ? 2 : 1)
    }

    @MainActor static func fit(_ name: String, width: CGFloat, base: CGFloat, floor: CGFloat, weight: CGFloat = 700) -> NameFit {
        fit(width: width, base: base, floor: floor) { (size: CGFloat) -> CGFloat in MBFont.width(name, size: size, weight: weight) }
    }
}

struct FittedName: View {
    var name: String
    var width: CGFloat
    var base: CGFloat
    var floor: CGFloat
    var color: Color
    var alignment: TextAlignment = .center

    var body: some View {
        let fit: NameFit = NameFit.fit(name, width: width, base: base, floor: floor)
        Text(name)
            .font(MBFont.fixed(size: fit.size, weight: 700))
            .foregroundStyle(color)
            .lineLimit(fit.lines)
            .minimumScaleFactor(0.9)
            .truncationMode(.tail)
            .multilineTextAlignment(alignment)
    }
}
