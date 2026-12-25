import SwiftUI
import QuartzCore
import UIKit

struct MBSliderMark: Equatable {
    var value: Double
    var label: String
}

struct MBSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var marks: [MBSliderMark] = []
    var label: String = ""

    @State private var dragging = false
    @State private var lastStepHaptic: CFTimeInterval = 0
    @State private var pulsing = false
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    private let thumb: CGFloat = 28

    private var span: Double { max(range.upperBound - range.lowerBound, .leastNonzeroMagnitude) }
    private func fraction(_ v: Double) -> Double { min(max((v - range.lowerBound) / span, 0), 1) }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let usable = max(geo.size.width - thumb, 1)
                let x = usable * fraction(value)
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.well).frame(height: 6)
                        .overlay(Capsule().strokeBorder(palette.hair, lineWidth: MB.Stroke.hair))
                    Capsule().fill(palette.ink(MB.litBrass, accent)).frame(width: x + thumb / 2, height: 6)
                    Circle()
                        .fill(palette.ink(MB.litBrass, accent))
                        .frame(width: thumb, height: thumb)
                        .scaleEffect(pulsing ? 1.2 : (dragging ? 1.12 : 1))
                        .animation(MBMotion.pressDown, value: dragging)
                        .animation(MBMotion.pressDown, value: pulsing)
                        .offset(x: x)
                }
                .frame(height: thumb)
                .contentShape(Rectangle())
                .mbHorizontalDrag(onMove: { (x: CGFloat) in
                    dragging = true
                    move(to: range.lowerBound + span * Double(min(max((x - thumb / 2) / usable, 0), 1)))
                }, onEnd: { dragging = false })
            }
            .frame(height: thumb)
            if !marks.isEmpty { markRow }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value.spoken)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: move(to: value + step)
            case .decrement: move(to: value - step)
            @unknown default: break
            }
        }
    }

    private var markRow: some View {
        GeometryReader { geo in
            let usable = max(geo.size.width - thumb, 1)
            ForEach(marks.indices, id: \.self) { i in
                VStack(spacing: 2) {
                    Rectangle().fill(palette.ink(MB.inkFaint, accent)).frame(width: 2, height: 12)
                    Text(marks[i].label).mbText(.micro, color: MB.inkFaint).fixedSize()
                }
                .position(x: thumb / 2 + usable * fraction(marks[i].value), y: 15)
            }
        }
        .frame(height: 30)
        .accessibilityHidden(true)
    }

    private func move(to raw: Double) {
        let snapped = step > 0 ? (raw / step).rounded() * step : raw
        let next = min(max(snapped, range.lowerBound), range.upperBound)
        guard next != value else { return }
        let crossed = marks.contains { m in
            (value < m.value && next >= m.value) || (value > m.value && next <= m.value)
        }
        value = next
        if crossed {
            MBHaptics.play(.detent)
            pulsing = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                pulsing = false
            }
        } else {
            let now = CACurrentMediaTime()
            if now - lastStepHaptic >= 0.05 {
                lastStepHaptic = now
                MBHaptics.play(.step)
            }
        }
    }
}

struct MBSwitch: View {
    @Binding var isOn: Bool
    var label: String = ""
    @Environment(\.mbMotion) private var motion
    @Environment(\.mbPalette) private var palette
    @Environment(\.mbAccent) private var accent

    var body: some View {
        Button {
            MBHaptics.play(.select)
            MBSound.play(.select)
            withAnimation(MBMotion.pill) { isOn.toggle() }
        } label: {
            ZStack {
                Capsule().fill(isOn ? palette.ink(MB.litBrass, accent) : palette.well)
                if !isOn { Capsule().strokeBorder(palette.ink(MB.hairStrong, accent), lineWidth: MB.Stroke.hair) }
                if motion.reduceMotion {
                    knob(palette.ink(MB.inkBright, accent)).offset(x: -10).opacity(isOn ? 0 : 1)
                    knob(palette.ink(MB.brassInk, accent)).offset(x: 10).opacity(isOn ? 1 : 0)
                } else {
                    knob(palette.ink(isOn ? MB.brassInk : MB.inkBright, accent)).offset(x: isOn ? 10 : -10)
                }
            }
            .frame(width: 52, height: 32)
            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }

    private func knob(_ colour: Color) -> some View {
        Circle().fill(colour).frame(width: 26, height: 26)
    }
}

struct MBStepper: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var unit: String = ""
    var decimals: Int = 0
    var label: String = ""
    var text: ((Double) -> String)? = nil

    @State private var repeating: Task<Void, Never>?
    @State private var held = false
    @State private var cancelled = false
    @State private var repeated = false
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(spacing: MB.Space.s) {
            button(.minus, delta: -step)
            Group {
                if let text {
                    Text(text(value)).mbText(.rowFigure).lineLimit(1).minimumScaleFactor(0.7).contentTransition(.numericText())
                } else {
                    MBRollingFigure(value: value, currency: nil, role: .rowFigure, kind: .amount, unit: unit, decimals: decimals)
                }
            }
            .frame(minWidth: 36)
            button(.plus, delta: step)
        }
        .padding(.horizontal, 3)
        .frame(height: 40)
        .background(Capsule().fill(palette.isPhone ? Color.clear : palette.onPage(MB.well)))
        .overlay(Capsule().strokeBorder(palette.isPhone ? Color.clear : palette.onPage(MB.hair), lineWidth: MB.Stroke.hair))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(text?(value) ?? value.spoken)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: change(step)
            case .decrement: change(-step)
            @unknown default: break
            }
        }
    }

    private func button(_ icon: MBIcon, delta: Double) -> some View {
        ZStack {
            if palette.isPhone {
                let shape = RoundedRectangle(cornerRadius: palette.look.radii.segment, style: .continuous)
                shape.fill(palette.surface)
                shape.strokeBorder(palette.edge, lineWidth: MB.Stroke.hair)
            } else {
                Circle().fill(Color.clear).mbGlass(Circle())
                Circle().strokeBorder(MBInk(MB.hairStrong), lineWidth: MB.Stroke.hair)
            }
            MBIconView(icon, size: 14, color: MB.ink)
        }
        .frame(width: palette.isPhone ? MB.Space.touch : 32, height: palette.isPhone ? MB.Space.touch : 32)
        .frame(width: MB.Space.touch, height: MB.Space.touch)
        .contentShape(Rectangle())
        .opacity(canChange(delta) ? 1 : 0.4)
        .simultaneousGesture(DragGesture(minimumDistance: 0)
            .onChanged { (drag: DragGesture.Value) in
                if max(abs(drag.translation.width), abs(drag.translation.height)) > 8 { cancel() }
                else if !held && !cancelled { begin(delta) }
            }
            .onEnded { _ in finish(delta) })
        .accessibilityHidden(true)
    }

    private func canChange(_ delta: Double) -> Bool {
        delta < 0 ? value > range.lowerBound : value < range.upperBound
    }

    private func change(_ delta: Double) {
        let next = min(max(value + delta, range.lowerBound), range.upperBound)
        guard next != value else { return }
        value = next
        MBHaptics.play(.step)
    }

    private func begin(_ delta: Double) {
        held = true
        repeating = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            while !Task.isCancelled {
                repeated = true
                change(delta)
                try? await Task.sleep(for: .milliseconds(80))
            }
        }
    }

    private func cancel() {
        cancelled = true
        repeating?.cancel()
        repeating = nil
    }

    private func finish(_ delta: Double) {
        let tapped: Bool = held && !cancelled && !repeated
        repeating?.cancel()
        repeating = nil
        held = false
        cancelled = false
        repeated = false
        if tapped { change(delta) }
    }
}

struct MBField: View {
    @Binding var text: String
    var placeholder: String = ""
    var prefix: String = ""
    var suffix: String = ""
    var message: String? = nil
    var keyboard: UIKeyboardType = .default
    var isAmount = false
    var lines: ClosedRange<Int> = 1...1
    var limit: Int? = nil
    var bare = false

    @FocusState private var focused: Bool
    @State private var shakes = 0
    @Environment(\.isEnabled) private var enabled
    @Environment(\.mbAccent) private var accent
    @Environment(\.mbMotion) private var motion
    @Environment(\.mbPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if !prefix.isEmpty { Text(prefix).mbText(isAmount ? .rowFigure : .body, color: MB.inkSoft) }
                TextField(placeholder, text: $text, axis: lines.upperBound > 1 ? .vertical : .horizontal)
                    .lineLimit(lines)
                    .textFieldStyle(.plain)
                    .keyboardType(isAmount ? .decimalPad : keyboard)
                    .focused($focused)
                    .mbText(isAmount ? .rowFigure : .body, color: MB.ink)
                if !suffix.isEmpty { Text(suffix).mbText(isAmount ? .rowFigure : .body, color: MB.inkSoft) }
                if focused && padOnly {
                    Button("Done") { focused = false }
                        .buttonStyle(MBQuietButtonStyle(textOnly: true))
                        .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
                        .contentShape(Rectangle())
                        .accessibilityIdentifier("field-done")
                }
            }
            .padding(.horizontal, MB.Space.fieldInset)
            .padding(.vertical, lines.upperBound > 1 ? 12 : 0)
            .frame(minHeight: lines.upperBound > 1 ? 48 : 44)
            .frame(height: lines.upperBound > 1 ? nil : 44)
            .background(RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous).fill(bare ? Color.clear : palette.well))
            .overlay {
                if !bare {
                    RoundedRectangle(cornerRadius: MB.Radius.control, style: .continuous)
                        .strokeBorder(edge, lineWidth: focused || message != nil ? 1.5 : MB.Stroke.hair)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            if let message {
                Text(message).mbText(.caption, color: MB.loss)
            }
            if let limit {
                Text("\(text.count)/\(limit)")
                    .mbText(.micro, color: MB.inkFaint)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .mbShake(shakes)
        .onChange(of: text) { _, new in
            if let limit, new.count > limit { text = String(new.prefix(limit)) }
        }
        .onChange(of: message) { old, new in
            if new != nil, new != old { shakes += 1 }
        }
        .onChange(of: enabled, initial: true) { _, on in
            if !on && focused { focused = false }
        }
        .animation(MBMotion.fade, value: focused)
    }

    private var padOnly: Bool {
        isAmount || [UIKeyboardType.decimalPad, .numberPad, .asciiCapableNumberPad, .phonePad].contains(keyboard)
    }

    private var edge: Color {
        if message != nil { return palette.ink(MB.loss, accent) }
        return focused ? accent.color : palette.hair
    }
}


struct KeyboardDismiss: ViewModifier {
    var showsDone: Bool = true

    static func hide() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    func body(content: Content) -> some View {
        content
            .background(Color.clear.contentShape(Rectangle()).onTapGesture { Self.hide() })
            .toolbar {
                if showsDone {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") { Self.hide() }.accessibilityIdentifier("keyboard-done")
                    }
                }
            }
    }
}

extension View {
    func keyboardDismissable(showsDone: Bool = true) -> some View { modifier(KeyboardDismiss(showsDone: showsDone)) }
}
