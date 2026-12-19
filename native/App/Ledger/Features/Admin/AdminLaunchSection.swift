import SwiftUI

struct CrashBuild: Decodable, Identifiable, Equatable, Sendable {
    struct Signature: Decodable, Equatable, Sendable {
        var signature: String
        var kind: String
        var count: Int
        var os: String
        var device: String
        var summary: String
    }

    var build: Int
    var version: String
    var count: Int
    var lastAt: Double
    var signatures: [Signature]

    var id: Int { build }
}

struct AdminLaunchSection: View {
    let model: AdminModel
    @Binding var pending: PendingAction?
    @State private var minBuild = ""
    @State private var maintenance = false
    @State private var message = ""
    @State private var storeURL = ""
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            settings
            crashes
        }
        .task(id: model.launch) { fill() }
    }

    private func fill() {
        guard let c = model.launch, !loaded else { return }
        minBuild = String(c.minBuild)
        maintenance = c.maintenance
        message = c.message
        storeURL = c.storeUrl
        loaded = true
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            AdminHeading(title: "Launch", note: "Players on an older build see Update required. With maintenance on, everyone but administrators sees Back soon.")
            AdminCard {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    AdminField(title: "Lowest build allowed", text: $minBuild, number: true, id: "admin-launch-min-build")
                    MBSegmented(selection: $maintenance, items: [false, true], title: { (on: Bool) -> String in on ? "Maintenance on" : "Maintenance off" }, style: .range, label: "Maintenance")
                        .accessibilityIdentifier("admin-launch-maintenance")
                    AdminField(title: "Message while away", text: $message, id: "admin-launch-message")
                    AdminField(title: "App Store page", text: $storeURL, id: "admin-launch-store")
                    Button("Save") {
                        MBHaptics.play(.tick)
                        let config = LaunchConfig(minBuild: AdminKit.number(minBuild) ?? 0, maintenance: maintenance, message: message, storeUrl: storeURL)
                        pending = PendingAction.online(
                            title: "Change the launch settings?",
                            effect: config.maintenance ? "Players are locked out until maintenance is switched off. The change is logged."
                                                       : "Builds below \(config.minBuild) must update. The change is logged.",
                            button: "Save", tone: .warning, icon: "power") {
                            Task { await model.setLaunch(config) }
                        }
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(model.busy)
                    .accessibilityIdentifier("admin-launch-save")
                }
            }
        }
    }

    private var crashes: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            AdminHeading(title: "Crashes", note: "Recent crashes and hangs by build. No player is attached to a report.")
            if model.crashes.isEmpty {
                AdminCard { Text("No reports yet.").mbText(.body, color: MB.inkSoft) }
            } else {
                ForEach(model.crashes) { (b: CrashBuild) in
                    AdminCard {
                        VStack(alignment: .leading, spacing: MB.Space.xs) {
                            AdminRow(title: "Build \(b.build)", detail: "Version " + b.version + " \u{00B7} last " + Date(timeIntervalSince1970: b.lastAt).formatted(date: .abbreviated, time: .shortened), value: "\(b.count)")
                            ForEach(Array(b.signatures.enumerated()), id: \.offset) { (_: Int, s: CrashBuild.Signature) in
                                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                                    Text(s.signature).mbText(.caption, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                                    Text("\(s.count) \u{00D7} " + s.kind + " \u{00B7} " + s.device + " \u{00B7} " + s.os).mbText(.caption, color: MB.inkFaint)
                                }
                            }
                        }
                    }
                    .accessibilityIdentifier("admin-crash-build-\(b.build)")
                }
            }
        }
    }
}
