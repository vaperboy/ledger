import Foundation

public enum BuildStageKind: String, Equatable, Sendable, CaseIterable {
    case permit, groundWorks, frame, windowsAndRoof, insideWork, handover
}

public enum BuildStageStatus: Equatable, Sendable { case done, now, next }

public struct BuildStageRead: Equatable, Sendable, Identifiable {
    public var kind: BuildStageKind
    public var status: BuildStageStatus
    public var startWeek: Int
    public var endWeek: Int
    public var floor: Int?
    public var floors: Int

    public var id: String { kind.rawValue }
}

public enum BuildStages {
    static func span(_ kind: BuildStageKind, rules: PropertyTuning.StageRules) -> (from: Double, to: Double) {
        switch kind {
        case .permit: return (0, 0)
        case .groundWorks: return (0, rules.groundWorksEnd)
        case .frame: return (rules.groundWorksEnd, rules.frameEnd)
        case .windowsAndRoof: return (rules.frameEnd, rules.windowsAndRoofEnd)
        case .insideWork: return (rules.windowsAndRoofEnd, rules.insideWorkEnd)
        case .handover: return (rules.insideWorkEnd, 1)
        }
    }

    public static func current(permitWeeksLeft: Int, progress: Double, floors: Int, tuning: PropertyTuning = .bundled) -> BuildStageKind {
        if permitWeeksLeft > 0 { return .permit }
        let shown: [BuildStageKind] = floors > 0 ? [.groundWorks, .frame, .windowsAndRoof, .insideWork] : [.insideWork]
        return shown.first { progress < span($0, rules: tuning.stages).to - 1e-9 } ?? .handover
    }

    public static func floorUnderWork(progress: Double, floors: Int, tuning: PropertyTuning = .bundled) -> Int {
        let frame = span(.frame, rules: tuning.stages)
        let share = min(max((progress - frame.from) / max(frame.to - frame.from, 1e-9), 0), 1)
        return min(max(Int(share * Double(floors)) + 1, 1), max(floors, 1))
    }

    public static func read(permitWeeksLeft: Int, hasPermit: Bool, progress: Double, weeks: Int, floors: Int, week: Int, tuning: PropertyTuning = .bundled) -> [BuildStageRead] {
        var kinds: [BuildStageKind] = hasPermit ? [.permit] : []
        kinds += floors > 0 ? [.groundWorks, .frame, .windowsAndRoof, .insideWork, .handover] : [.insideWork, .handover]
        let now = current(permitWeeksLeft: permitWeeksLeft, progress: progress, floors: floors, tuning: tuning)
        let order = BuildStageKind.allCases
        let at = order.firstIndex(of: now) ?? 0
        let weekAt: (Double) -> Int = { share in week + permitWeeksLeft + Int((max(share - progress, 0) * Double(max(weeks, 1)) - 1e-6).rounded(.up)) }
        return kinds.map { kind in
            let index = order.firstIndex(of: kind) ?? 0
            let status: BuildStageStatus = index < at ? .done : index == at ? .now : .next
            let span = span(kind, rules: tuning.stages)
            let from = floors > 0 || kind == .permit ? span.from : (kind == .insideWork ? 0 : span.from)
            return BuildStageRead(
                kind: kind, status: status,
                startWeek: kind == .permit ? week : weekAt(from),
                endWeek: kind == .permit ? week + permitWeeksLeft : weekAt(span.to),
                floor: kind == .frame && status == .now ? floorUnderWork(progress: progress, floors: floors, tuning: tuning) : nil,
                floors: floors
            )
        }
    }
}
