import Countries
import SwiftUI

struct WardrobeSettingsPart: View {
    @Environment(GameStore.self) private var store
    @State private var haptics = MBHaptics.enabled
    @State private var sounds = MBSound.enabled
    @State private var volume = MBSound.volume

    var body: some View {
        SettingsRow(icon: .sound, tint: MBSettingsTint.sounds, title: "Sounds", detail: "Silent when the ringer is off.") {
            SettingsSwitch(isOn: $sounds, label: "Sounds").accessibilityIdentifier("settings-sounds")
        }
        .onChange(of: sounds) { _, v in soundsChanged(v) }
        if sounds {
            volumeRow.padding(.vertical, MB.Space.s)
        }
        SettingsRow(icon: .phone, tint: MBSettingsTint.vibration, title: "Vibration", detail: "Feel taps, money and events.") {
            SettingsSwitch(isOn: $haptics, label: "Vibration").accessibilityIdentifier("settings-haptics")
        }
        .onChange(of: haptics) { _, v in hapticsChanged(v) }
    }

    private var volumeRow: some View {
        HStack(spacing: MB.Space.m) {
            Text("Volume").mbText(.micro, color: MB.inkSoft)
            MBSlider(value: $volume, range: 0...1, step: 0.1, marks: [], label: "Volume")
            Text("\(Figures.percent(volume, decimals: 0))").mbText(.smallFigure, color: MB.ink)
                .frame(minWidth: 44, alignment: .trailing)
        }
        .onChange(of: volume) { _, v in
            MBSound.volume = v
            MBSound.play(.coinIn(.m))
        }
    }

    private func hapticsChanged(_ v: Bool) {
        MBHaptics.enabled = v
        if v { MBHaptics.play(.pressMain) }
        store.saved("haptic feedback " + (v ? "on" : "off"))
    }

    private func soundsChanged(_ v: Bool) {
        MBSound.enabled = v
        if v { MBSound.play(.reward) }
        store.saved("sounds " + (v ? "on" : "off"))
    }
}
