import Foundation
import MetricKit

struct CrashReport: Codable, Equatable, Sendable {
    var build: Int
    var version: String
    var os: String
    var device: String
    var kind: String
    var signature: String
    var summary: String

    static func topFrames(from tree: Data, limit: Int = 8) -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: tree) as? [String: Any],
              let stacks = root["callStacks"] as? [[String: Any]] else { return [] }
        let attributed = stacks.first { (s: [String: Any]) -> Bool in s["threadAttributed"] as? Bool == true } ?? stacks.first
        var node = (attributed?["callStackRootFrames"] as? [[String: Any]])?.first
        var lines: [String] = []
        while let frame = node, lines.count < limit {
            let name = frame["binaryName"] as? String ?? "unknown"
            let offset = frame["offsetIntoBinaryTextSegment"] as? Int ?? 0
            lines.append(name + "+" + String(offset))
            node = (frame["subFrames"] as? [[String: Any]])?.first
        }
        return lines
    }

    static func clipped(_ text: String, _ limit: Int) -> String { String(text.prefix(limit)) }
}

@MainActor
final class CrashReporter: NSObject, MXMetricManagerSubscriber {
    static let shared = CrashReporter()

    private static let pendingKey = "crashReports.pending"
    private static let seenKey = "crashReports.lastPayloadEnd"
    private static let pendingLimit = 20

    private var started = false

    func start() {
        guard !started else { return }
        started = true
        MXMetricManager.shared.add(self)
        take(MXMetricManager.shared.pastDiagnosticPayloads)
    }

    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        Task { @MainActor in self.take(payloads) }
    }

    func flush(service: any OnlineService) async {
        var left: [CrashReport] = []
        for report in pending() {
            do { try await service.reportCrash(report) } catch { left.append(report) }
        }
        store(left)
    }

    private func take(_ payloads: [MXDiagnosticPayload]) {
        let seen = UserDefaults.standard.double(forKey: Self.seenKey)
        let fresh = payloads.filter { (p: MXDiagnosticPayload) -> Bool in p.timeStampEnd.timeIntervalSince1970 > seen }
        guard !fresh.isEmpty else { return }
        var all = pending()
        for payload in fresh { all += Self.reports(from: payload) }
        store(all)
        UserDefaults.standard.set(fresh.map { (p: MXDiagnosticPayload) -> Double in p.timeStampEnd.timeIntervalSince1970 }.max() ?? seen, forKey: Self.seenKey)
    }

    private static func reports(from payload: MXDiagnosticPayload) -> [CrashReport] {
        var out: [CrashReport] = []
        for d in payload.crashDiagnostics ?? [] {
            let frames = CrashReport.topFrames(from: d.callStackTree.jsonRepresentation())
            let reason = d.terminationReason ?? ""
            let head = "crash signal " + (d.signal?.stringValue ?? "?") + " type " + (d.exceptionType?.stringValue ?? "?") + " code " + (d.exceptionCode?.stringValue ?? "?")
            out.append(report(d, kind: "crash", signature: head + " " + (frames.first ?? reason), summary: ([reason] + frames).joined(separator: "\n")))
        }
        for d in payload.hangDiagnostics ?? [] {
            let frames = CrashReport.topFrames(from: d.callStackTree.jsonRepresentation())
            out.append(report(d, kind: "hang", signature: "hang " + (frames.first ?? "unknown"), summary: frames.joined(separator: "\n")))
        }
        for d in payload.cpuExceptionDiagnostics ?? [] {
            let frames = CrashReport.topFrames(from: d.callStackTree.jsonRepresentation())
            out.append(report(d, kind: "cpu", signature: "cpu " + (frames.first ?? "unknown"), summary: frames.joined(separator: "\n")))
        }
        for d in payload.diskWriteExceptionDiagnostics ?? [] {
            let frames = CrashReport.topFrames(from: d.callStackTree.jsonRepresentation())
            out.append(report(d, kind: "disk", signature: "disk " + (frames.first ?? "unknown"), summary: frames.joined(separator: "\n")))
        }
        return out
    }

    private static func report(_ d: MXDiagnostic, kind: String, signature: String, summary: String) -> CrashReport {
        CrashReport(
            build: Int(d.metaData.applicationBuildVersion) ?? 0,
            version: CrashReport.clipped(d.applicationVersion, 32),
            os: CrashReport.clipped(d.metaData.osVersion, 64),
            device: CrashReport.clipped(d.metaData.deviceType, 64),
            kind: kind,
            signature: CrashReport.clipped(signature, 200),
            summary: CrashReport.clipped(summary, 2000))
    }

    private func pending() -> [CrashReport] {
        UserDefaults.standard.data(forKey: Self.pendingKey).flatMap { try? JSONDecoder().decode([CrashReport].self, from: $0) } ?? []
    }

    private func store(_ reports: [CrashReport]) {
        let kept = Array(reports.suffix(Self.pendingLimit))
        UserDefaults.standard.set(try? JSONEncoder().encode(kept), forKey: Self.pendingKey)
    }
}
