import SwiftUI
import Simulation

private struct MBDayNightPage: ViewModifier {
    var on: Bool
    @State private var day: Bool = DayLight.isDay(Date())

    func body(content: Content) -> some View {
        content.mbPageLook(on ? (day ? MBAppLook.plotDay : MBAppLook.plotNight) : nil)
    }
}

extension View {
    func mbDayNightLook(if on: Bool = true) -> some View { modifier(MBDayNightPage(on: on)) }
}

struct PlacePageHeader: View {
    var title: String
    var subtitle: String = ""
    var place: String = "Map"

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            MBAppBack()
            VStack(spacing: 0) {
                Text(title).mbFace(18, 800, MB.ink, .title).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                if !subtitle.isEmpty { Text(subtitle).mbFace(13, 500, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7) }
            }
            .frame(maxWidth: .infinity)
            MBAppTools(place: place)
        }
        .mbHeaderRow(inset: MB.Space.s)
    }
}

struct PlaceHero<Picture: View>: View {
    var title: String
    var subtitle: String = ""
    var place: String = "Map"
    var height: CGFloat = 290
    @ViewBuilder var picture: () -> Picture
    @Environment(\.mbPalette) private var palette

    var body: some View {
        picture()
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipped()
            .overlay(alignment: .top) {
                LinearGradient(colors: [palette.ground, palette.ground.opacity(0.75), palette.ground.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 120)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [palette.ground.opacity(0), palette.ground], startPoint: .top, endPoint: .bottom)
                    .frame(height: 70)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .top) { PlacePageHeader(title: title, subtitle: subtitle, place: place) }
            .padding(.horizontal, -MB.Space.page)
    }
}

struct PlaceHeadline: View {
    var title: String
    var sentence: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbFace(27, 800, MB.ink, .title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !sentence.isEmpty { Text(sentence).mbFace(15, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PlaceFact: Identifiable {
    var value: String
    var label: String
    var note: String = ""
    var tint: Color = MB.gain
    var id: String { label }
}

struct PlaceFacts: View {
    var facts: [PlaceFact]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if type.isAccessibilitySize {
            VStack(alignment: .leading, spacing: MB.Space.m) { columns }
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .top, spacing: MB.Space.s) { columns }
        }
    }

    private var columns: some View {
        ForEach(facts) { (fact: PlaceFact) in
            VStack(alignment: .leading, spacing: 0) {
                Text(fact.value).mbFace(20, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
                Text(fact.label).mbFace(12, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                if !fact.note.isEmpty { Text(fact.note).mbFace(12, 700, fact.tint).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

struct PlaceLinkRow: View {
    var icon: MBIcon
    var title: String
    var detail: String = ""
    var identifier: String
    var action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            MBHairline()
            Button {
                MBHaptics.play(.tick)
                action()
            } label: {
                HStack(spacing: MB.Space.m) {
                    MBIconView(icon, size: MB.Icon.m, color: MB.brass)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(title).mbFace(16, 700, MB.ink)
                        if !detail.isEmpty { Text(detail).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                    }
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                }
                .padding(.vertical, MB.Space.s)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(identifier)
        }
    }
}

struct PlaceTile: View {
    var icon: MBIcon
    var title: String
    var detail: String
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                MBIconView(icon, size: MB.Icon.m, color: MB.brass)
                Spacer(minLength: MB.Space.xs)
                Text(title).mbFace(15, 700, MB.ink).lineLimit(2).minimumScaleFactor(0.8)
                Text(detail).mbFace(12, 500, MB.inkSoft).lineLimit(2).minimumScaleFactor(0.7)
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

struct PlaceTiles<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if type.isAccessibilitySize {
            VStack(spacing: MB.Space.s) { content() }
        } else {
            HStack(alignment: .top, spacing: MB.Space.s) { content() }
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct PlaceOpenRow<Content: View>: View {
    var icon: MBIcon
    var title: String
    var detail: String = ""
    var identifier: String
    @Binding var open: Bool
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MBHairline()
            Button {
                MBHaptics.play(.tick)
                open.toggle()
            } label: {
                HStack(spacing: MB.Space.m) {
                    MBIconView(icon, size: MB.Icon.m, color: MB.brass)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(title).mbFace(16, 700, MB.ink)
                        if !detail.isEmpty { Text(detail).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                    }
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                        .rotationEffect(.degrees(open ? -90 : 90))
                }
                .padding(.vertical, MB.Space.s)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(identifier)
            if open {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, MB.Space.m)
            }
        }
    }
}
