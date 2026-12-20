import Countries
import SwiftUI

struct WardrobeSettingsPart: View {
    @Environment(GameStore.self) private var store
    @State private var haptics = MBHaptics.enabled
    @State private var sounds = MBSound.enabled
    @State private var volume = MBSound.volume

    var body: some View {
        VStack(spacing: MB.Space.gutter) {
            card {
                row(.sound, "Sounds", "Silent when the ringer is off.") { MBSwitch(isOn: $sounds, label: "Sounds").accessibilityIdentifier("settings-sounds") }
                if sounds {
                    HStack(spacing: MB.Space.m) {
                        Text("Volume").mbText(.micro, color: MB.inkSoft)
                        MBSlider(value: $volume, range: 0...1, step: 0.1, marks: [], label: "Volume")
                        Text("\(Figures.percent(volume, decimals: 0))").mbText(.smallFigure, color: MB.ink)
                            .frame(minWidth: 44, alignment: .trailing)
                    }
                }
            }
            card {
                row(.haptic, "Haptics", "Feel taps, money and events.") { MBSwitch(isOn: $haptics, label: "Haptics").accessibilityIdentifier("settings-haptics") }
            }
        }
        .onChange(of: haptics) { _, v in
            MBHaptics.enabled = v
            if v { MBHaptics.play(.pressMain) }
            store.saved("haptic feedback " + (v ? "on" : "off"))
        }
        .onChange(of: sounds) { _, v in
            MBSound.enabled = v
            if v { MBSound.play(.reward) }
            store.saved("sounds " + (v ? "on" : "off"))
        }
        .onChange(of: volume) { _, v in
            MBSound.volume = v
            MBSound.play(.coinIn(.m))
        }
    }

    private func row<Control: View>(_ icon: MBIcon, _ title: String, _ caption: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: MB.Space.m) {
            MBIconView(icon, size: 18, color: MB.brass)
                .frame(width: 36, height: 36)
                .mbWell(radius: 18)
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.cardTitle, color: MB.ink)
                Text(caption).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: MB.Space.s)
            control()
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) { content() }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
    }
}
