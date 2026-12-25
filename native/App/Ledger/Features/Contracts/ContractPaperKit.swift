import SwiftUI
import Countries

struct ContractDayBoxes: Equatable, Sendable {
    static let columns = 26
    static let mostBoxes = 130

    var count: Int
    var filled: Int
    var daysEach: Int
    var daysPaid: Int
    var daysLeft: Int

    init(termDays: Int, daysLeft left: Int) {
        let term: Int = max(termDays, 0)
        daysLeft = min(max(left, 0), term)
        daysPaid = term - daysLeft
        daysEach = max(1, (term + Self.mostBoxes - 1) / Self.mostBoxes)
        count = (term + daysEach - 1) / daysEach
        filled = daysLeft == 0 ? count : min(daysPaid / daysEach, count)
    }

    var caption: String { daysEach == 1 ? "" : "Each box is \(daysEach) days" }
}

struct ContractDesk<Content: View>: View {
    var title: String
    @ViewBuilder var content: () -> Content
    @Environment(\.mbPalette) private var palette

    private var deskPalette: MBPalette {
        var look: MBAppLook = palette.look
        look.ink = MBPaperTone.deskInk
        look.inkSoft = MBPaperTone.deskInk
        return MBPalette.inside(look)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: MB.Space.xs) {
                MBAppBack(color: MBPaperTone.deskInk)
                Text(title).mbFace(15, 600, MBPaperTone.deskInk).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                Spacer(minLength: MB.Space.s)
                MBAppTools(place: title).environment(\.mbPalette, deskPalette)
            }
            .mbHeaderRow(inset: MB.Space.s)
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.l) { content() }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(MB.Space.stageSide)
                    .background(RoundedRectangle(cornerRadius: MBLandShape.paper, style: .continuous).fill(MBPaperTone.sheet).mbPaperShadow())
                    .padding(.horizontal, MB.Space.l)
                    .padding(.vertical, MB.Space.xs)
            }
        }
        .background { MBPaperTone.desk.ignoresSafeArea() }
        .preference(key: MBBarBackingKey.self, value: MBPaperTone.desk)
        .mbAppPage()
    }
}

struct PaperSignPage<Content: View>: View {
    var title: String
    var heading: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        ContractDesk(title: title) {
            PaperTitle(title: heading, line: title)
            content()
        }
        .mbPhoneStyle(MBAppLook.contractPaper)
    }
}

struct PaperTitle: View {
    var title: String
    var line: String
    var seal = false

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(title).mbFace(22, 700, MB.ink, .title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(line).mbFace(14, 400, MB.ink, .title).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.xs)
            if seal { PaperSeal() }
        }
    }
}

struct PaperSeal: View {
    var body: some View {
        Canvas { (context: inout GraphicsContext, size: CGSize) in
            let outer = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            context.stroke(Path(ellipseIn: outer), with: .color(MBPaperTone.seal), lineWidth: MB.Stroke.rim)
            context.stroke(Path(ellipseIn: outer.insetBy(dx: 5, dy: 5)), with: .color(MBPaperTone.seal), lineWidth: MB.Stroke.hair)
            var peaks = Path()
            peaks.move(to: CGPoint(x: size.width * 0.27, y: size.height * 0.63))
            peaks.addLine(to: CGPoint(x: size.width * 0.43, y: size.height * 0.38))
            peaks.addLine(to: CGPoint(x: size.width * 0.53, y: size.height * 0.53))
            peaks.addLine(to: CGPoint(x: size.width * 0.61, y: size.height * 0.44))
            peaks.addLine(to: CGPoint(x: size.width * 0.74, y: size.height * 0.63))
            peaks.closeSubpath()
            context.stroke(peaks, with: .color(MBPaperTone.seal), lineWidth: MB.Stroke.rim)
        }
        .frame(width: 68, height: 68)
        .accessibilityHidden(true)
    }
}

struct PaperRow: View {
    var line: ContractRowLine

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(line.label).mbFace(14, 400, MB.ink, .title)
                Spacer(minLength: MB.Space.s)
                Text(line.value).mbFace(14, 700, MB.ink, .title).multilineTextAlignment(.trailing).lineLimit(2).minimumScaleFactor(0.6)
            }
            .frame(minHeight: 38)
            Line()
                .stroke(MBPaperTone.dots, style: StrokeStyle(lineWidth: MB.Stroke.hair, dash: [1, 3]))
                .frame(height: MB.Stroke.hair)
        }
        .accessibilityElement(children: .combine)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return path
        }
    }
}

struct PaperClause: View {
    var number: Int
    var clause: ContractClause

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.l) {
            Text("\(number)").mbFace(14, 700, MB.ink, .title).frame(minWidth: MB.Space.page, alignment: .leading)
            (Text(clause.lead).bold() + Text(" " + clause.text))
                .mbFace(14, 400, MB.ink, .title)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

struct PaperSwitch: View {
    var options: [ContractOption]
    var chosen: String
    var identifier: (String) -> String
    var pick: (String) -> Void
    @Environment(\.mbPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.xs) {
                ForEach(options) { (o: ContractOption) in segment(o) }
            }
            .padding(MB.Space.xs)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(palette.track))
            ForEach(options.filter { $0.blocked != nil }) { (o: ContractOption) in
                Text("\(o.title): \(o.blocked ?? "")").mbFace(12, 500, MB.caution)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("contract-blocked-\(o.id)")
            }
        }
    }

    private func segment(_ o: ContractOption) -> some View {
        let on: Bool = o.id == chosen
        return Button {
            MBHaptics.play(.select)
            pick(o.id)
        } label: {
            Text(o.title)
                .mbFace(13, 600)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .background(RoundedRectangle(cornerRadius: MB.Radius.thumb, style: .continuous).fill(on ? MBPaperTone.sheet : Color.clear))
                .opacity(o.blocked == nil ? 1 : 0.5)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .disabled(o.blocked != nil)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(identifier(o.id))
    }
}

struct PaperDays: View {
    var boxes: ContractDayBoxes
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: MB.Space.xxs), count: ContractDayBoxes.columns)
        VStack(alignment: .leading, spacing: MB.Space.snug) {
            LazyVGrid(columns: columns, spacing: MB.Space.snug) {
                ForEach(0..<boxes.count, id: \.self) { (index: Int) in
                    let full: Bool = index < boxes.filled && (shown || reduceMotion)
                    Rectangle()
                        .fill(full ? MBAppLook.contractPaper.accent : Color.clear)
                        .overlay(Rectangle().strokeBorder(full ? MBAppLook.contractPaper.accent : MBPaperTone.rule, lineWidth: MB.Stroke.hair))
                        .frame(height: MB.Icon.s)
                }
            }
            HStack(spacing: MB.Space.s) {
                Text("\(Figures.counted(boxes.daysPaid, "day", "days")) paid").mbFace(12, 500, MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text("\(Figures.counted(boxes.daysLeft, "day", "days")) left").mbFace(12, 500, MB.inkSoft)
            }
            if !boxes.caption.isEmpty { Text(boxes.caption).mbFace(11, 500, MB.inkSoft) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Figures.counted(boxes.daysPaid, "day", "days")) paid, \(Figures.counted(boxes.daysLeft, "day", "days")) left")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(MBMotion.reveal) { shown = true }
        }
    }
}

struct PaperStamp: View {
    var body: some View {
        Text("SIGNED")
            .mbFace(20, 700, MBPaperTone.stamp, .title)
            .padding(.horizontal, MB.Space.l)
            .padding(.vertical, MB.Space.snug)
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).strokeBorder(MBPaperTone.stamp, lineWidth: MB.Stroke.rim))
            .padding(MB.Space.xs)
            .overlay(RoundedRectangle(cornerRadius: MB.Radius.slot, style: .continuous).strokeBorder(MBPaperTone.stamp, lineWidth: MB.Stroke.hair))
            .rotationEffect(.degrees(-13))
            .accessibilityLabel("Signed")
    }
}

struct PaperSignature: View {
    var ink: SignatureInk

    var body: some View {
        MBSignatureBox(ink: ink, height: MB.Space.xxl * 3)
            .padding(MB.Space.xs)
            .background(RoundedRectangle(cornerRadius: MBLandShape.pad, style: .continuous).fill(MBPaperTone.pad))
            .mbPaperInk()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Your signature")
    }
}
