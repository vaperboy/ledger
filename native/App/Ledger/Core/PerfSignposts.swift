import Foundation
import QuartzCore
import os
import Countries

enum Perf {
    static let subsystem = "Ledger"
    static let category = "Perf"
    static let signposter = OSSignposter(subsystem: subsystem, category: category)
    static let stallLogger = Logger(subsystem: subsystem, category: "DayTurn")
    static let launchLogger = Logger(subsystem: subsystem, category: "Launch")

    enum Span { case dayAdvance, dayCompute, dayApply, screenOpen, tabSwitch, popupShow, imageDecode, avatarFlatten, launch, saveFlush }
    enum Mark { case actRefused, dayTurnStalled }

    @MainActor private static var launchState: OSSignpostIntervalState?
    @MainActor private static var launchDone = false
    @MainActor fileprivate static var launchBegun: CFTimeInterval?
    @MainActor fileprivate static var startMenuLogged = false

    static func begin(_ span: Span) -> OSSignpostIntervalState {
        let id = signposter.makeSignpostID()
        switch span {
        case .dayAdvance: return signposter.beginInterval("DayAdvance", id: id)
        case .dayCompute: return signposter.beginInterval("DayCompute", id: id)
        case .dayApply: return signposter.beginInterval("DayApply", id: id)
        case .screenOpen: return signposter.beginInterval("ScreenOpen", id: id)
        case .tabSwitch: return signposter.beginInterval("TabSwitch", id: id)
        case .popupShow: return signposter.beginInterval("PopupShow", id: id)
        case .imageDecode: return signposter.beginInterval("ImageDecode", id: id)
        case .avatarFlatten: return signposter.beginInterval("AvatarFlatten", id: id)
        case .launch: return signposter.beginInterval("Launch", id: id)
        case .saveFlush: return signposter.beginInterval("SaveFlush", id: id)
        }
    }

    static func end(_ span: Span, _ state: OSSignpostIntervalState) {
        switch span {
        case .dayAdvance: signposter.endInterval("DayAdvance", state)
        case .dayCompute: signposter.endInterval("DayCompute", state)
        case .dayApply: signposter.endInterval("DayApply", state)
        case .screenOpen: signposter.endInterval("ScreenOpen", state)
        case .tabSwitch: signposter.endInterval("TabSwitch", state)
        case .popupShow: signposter.endInterval("PopupShow", state)
        case .imageDecode: signposter.endInterval("ImageDecode", state)
        case .avatarFlatten: signposter.endInterval("AvatarFlatten", state)
        case .launch: signposter.endInterval("Launch", state)
        case .saveFlush: signposter.endInterval("SaveFlush", state)
        }
    }

    static func event(_ mark: Mark) {
        switch mark {
        case .actRefused: signposter.emitEvent("ActRefused")
        case .dayTurnStalled:
            signposter.emitEvent("DayTurnStalled")
            stallLogger.error("Day turn produced no result in time; turn abandoned")
        }
    }
}

@MainActor
extension Perf {
    static func launchBegan() {
        guard launchState == nil, !launchDone else { return }
        launchState = begin(.launch)
        launchBegun = CACurrentMediaTime()
    }

    static func launchStep(_ name: String) {
        guard !startMenuLogged else { return }
        launchLogger.notice("Launch step \(name, privacy: .public) at \(secondsSinceProcessStart, format: .fixed(precision: 2), privacy: .public) s")
    }

    static func startMenuShown() {
        guard !startMenuLogged else { return }
        startMenuLogged = true
        signposter.emitEvent("StartMenu")
        launchLogger.notice("Start menu after \(secondsSinceProcessStart, format: .fixed(precision: 2), privacy: .public) s from process start")
    }

    private static var secondsSinceProcessStart: Double {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var query: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&query, u_int(query.count), &info, &size, nil, 0) == 0 else { return -1 }
        let began = info.kp_proc.p_un.__p_starttime
        return Date().timeIntervalSince1970 - (Double(began.tv_sec) + Double(began.tv_usec) / 1_000_000)
    }

    static func launchEnded() {
        guard !launchDone, let state = launchState else { return }
        launchDone = true
        launchState = nil
        if let began = launchBegun { Analytics.shared.screenTook("launch", seconds: CACurrentMediaTime() - began, limitMs: Analytics.slowLaunchMs) }
        Task { @MainActor in
            end(.launch, state)
        }
    }
}

@MainActor
enum TabSwitchTimer {
    private static var started: (tab: AppTab, at: CFTimeInterval, state: OSSignpostIntervalState)?
    #if DEBUG
    private static let logger = Logger(subsystem: "Ledger", category: "Navigation")
    #endif

    static func begin(_ tab: AppTab) {
        started = (tab: tab, at: CACurrentMediaTime(), state: Perf.begin(.tabSwitch))
    }

    static func end(_ tab: AppTab) {
        guard let s = started, s.tab == tab else { return }
        started = nil
        Task { @MainActor in
            Perf.end(.tabSwitch, s.state)
            Analytics.shared.screenTook("tab." + tab.rawValue, seconds: CACurrentMediaTime() - s.at)
            #if DEBUG
            let ms: Double = (CACurrentMediaTime() - s.at) * 1000
            let text: String = NumberStyle.home.number(ms, decimals: 1)
            logger.debug("Tab switch to \(tab.rawValue, privacy: .public): \(text, privacy: .public) ms")
            #endif
        }
    }
}

@MainActor
enum ScreenOpenTimer {
    private static var pending: [String: (at: CFTimeInterval, state: OSSignpostIntervalState)] = [:]

    static func begin(_ key: String) {
        pending[key] = (at: CACurrentMediaTime(), state: Perf.begin(.screenOpen))
    }

    static func end(_ key: String) {
        guard let opened = pending.removeValue(forKey: key) else { return }
        Task { @MainActor in
            Perf.end(.screenOpen, opened.state)
            Analytics.shared.screenTook(screenName(key), seconds: CACurrentMediaTime() - opened.at)
        }
    }

    nonisolated static func screenName(_ key: String) -> String {
        key.split(separator: ".").filter { (part: Substring) -> Bool in !part.contains { (c: Character) -> Bool in c.isNumber } }.joined(separator: ".")
    }
}
