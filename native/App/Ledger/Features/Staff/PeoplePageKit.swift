import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

struct PeoplePronoun: Equatable {
    var subject: String
    var object: String
    var owner: String

    static let he = PeoplePronoun(subject: "he", object: "him", owner: "his")
    static let she = PeoplePronoun(subject: "she", object: "her", owner: "her")

    var Subject: String { subject.prefix(1).uppercased() + subject.dropFirst() }
    var Owner: String { owner.prefix(1).uppercased() + owner.dropFirst() }

    static func of(face: String?, name: String) -> PeoplePronoun {
        FaceCatalog.gender(face: face, name: name) == "F" ? .she : .he
    }
}

struct PeopleRoom: ViewModifier {
    @Environment(GameStore.self) private var store
    let companyID: Int

    private var face: CompanyFace? {
        guard let e = store.engine, let co = e.state.company(companyID) else { return nil }
        return CompanyFace(name: co.name, detail: "", tradeID: co.type, logoID: e.companyLogoID(companyID: companyID),
                           hue: e.companyStyle(companyID: companyID).theme, mark: "", backdropID: e.companyBackdrop(companyID: companyID), rating: "")
    }

    func body(content: Content) -> some View {
        content
            .environment(\.mbPlaceGround, face.map { MBPlaceGround.room($0) })
            .modifier(CompanyColours(companyID: companyID))
    }
}

extension View {
    func peopleRoom(_ companyID: Int) -> some View { modifier(PeopleRoom(companyID: companyID)) }
}

struct PeopleCutout: View {
    var face: String?
    var name: String
    var height: CGFloat
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if let face, FaceKey(face) != nil {
            PersonCutout(key: MBArtKey.face(face), name: name, height: type.isAccessibilitySize ? height * 0.7 : height)
        } else {
            MBPortrait(face: nil, name: name, mood: nil, size: .hero, label: name, ring: .none)
                .frame(maxWidth: .infinity)
        }
    }
}

struct PeopleTopFade: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: MB.Space.xxl)
            Rectangle()
        }
        .ignoresSafeArea(edges: .bottom)
    }
}

struct PeopleHeadline: View {
    var title: String
    var line: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("people-headline")
            if !line.isEmpty {
                Text(line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("people-line")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PeopleFigure: Identifiable {
    var id: String
    var value: String
    var caption: String
    var tint: Color = MB.ink
}

struct PeopleFigures: View {
    var figures: [PeopleFigure]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.m) { list }
            VStack(alignment: .leading, spacing: MB.Space.m) { list }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var list: some View {
        ForEach(figures) { f in
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(f.value).mbText(.cardFigure, color: f.tint).lineLimit(1).minimumScaleFactor(0.6)
                Text(f.caption).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(f.id)
        }
    }
}

struct PeopleLink: View {
    var icon: MBIcon?
    var title: String
    var value: String = ""
    var note: String? = nil
    var danger = false
    var id: String
    var action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            if danger || note != nil {
                HStack(spacing: MB.Space.m) {
                    if let icon { MBIconView(icon, size: MB.Icon.m, color: danger ? MB.loss : MB.brass).frame(width: MBRowMetrics.slot) }
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(title).mbText(.name, color: danger ? MB.loss : MB.ink).fixedSize(horizontal: false, vertical: true)
                        if let note { Text(note).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                    }
                    Spacer(minLength: MB.Space.s)
                    if !value.isEmpty { Text(value).mbText(.rowFigure).multilineTextAlignment(.trailing) }
                    MBIconView(.chevron, size: 14, color: MB.inkFaint)
                }
                .padding(.vertical, MB.Space.m)
                .frame(minHeight: MB.Space.row)
                .contentShape(Rectangle())
            } else {
                MBRow(title: title, chevron: true, leading: {
                    if let icon { MBIconView(icon, size: MB.Icon.m, color: MB.brass) }
                }, trailing: {
                    if !value.isEmpty { Text(value).mbText(.caption, color: MB.inkSoft).multilineTextAlignment(.trailing) }
                })
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(id)
    }
}

struct PeopleSays: View {
    var text: String
    var name: String

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: MB.Radius.card, bottomLeadingRadius: MB.Radius.tick,
                                           bottomTrailingRadius: MB.Radius.card, topTrailingRadius: MB.Radius.card, style: .continuous)
        Text(text)
            .mbText(.body, color: MB.picturePlate)
            .fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.l)
            .background(shape.fill(MB.paper))
            .accessibilityLabel("\(name) says: \(text)")
    }
}

struct PeopleRoundFace: View {
    var face: String?
    var name: String

    var body: some View {
        MBPortrait(face: face.flatMap { FaceKey($0) == nil ? nil : MBArtKey.face($0) }, name: name, mood: nil, size: .l, label: name, ring: .none)
    }
}

struct PeopleWideButton: View {
    var title: String
    var primary = true
    var disabled = false
    var id: String
    var action: () -> Void

    var body: some View {
        if primary {
            button.buttonStyle(MBPrimaryButtonStyle(size: .large))
        } else {
            button.buttonStyle(MBSecondaryButtonStyle(size: .large))
        }
    }

    private var button: some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity).multilineTextAlignment(.center) }
            .disabled(disabled)
            .accessibilityIdentifier(id)
    }
}
