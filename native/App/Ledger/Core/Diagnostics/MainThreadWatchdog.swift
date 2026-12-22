#if DEBUG
import Foundation
import Darwin
import os

private let watchdogDepth: Int32 = 128
nonisolated(unsafe) private let watchdogFrames = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: Int(watchdogDepth))
nonisolated(unsafe) private var watchdogCount: Int32 = 0

enum MainThreadWatchdog {
    static let argument = "-ui-watchdog"
    private static let stall: TimeInterval = 2
    private static let window: TimeInterval = 5
    private static let busy: TimeInterval = 1
    private static let log = Logger(subsystem: "Ledger", category: "Watchdog")

    static func startIfAsked() {
        guard ProcessInfo.processInfo.arguments.contains(argument) else { return }
        watchdogFrames.initialize(repeating: nil, count: Int(watchdogDepth))
        signal(SIGUSR2) { _ in watchdogCount = backtrace(watchdogFrames, watchdogDepth) }
        let main: pthread_t = pthread_self()
        Thread.detachNewThread { watch(main) }
    }

    private static func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    private static func watch(_ main: pthread_t) {
        let waiting = OSAllocatedUnfairLock<(sent: TimeInterval?, late: TimeInterval)>(initialState: (nil, 0))
        var windowStart: TimeInterval = now()
        var reported: TimeInterval = 0
        while true {
            let send: Bool = waiting.withLock { state in
                guard state.sent == nil else { return false }
                state.sent = now()
                return true
            }
            if send {
                DispatchQueue.main.async {
                    waiting.withLock { state in
                        if let sent = state.sent { state.late += now() - sent }
                        state.sent = nil
                    }
                }
            }
            Thread.sleep(forTimeInterval: 0.1)
            let state = waiting.withLock { $0 }
            let blocked: TimeInterval = state.sent.map { now() - $0 } ?? 0
            if blocked < stall { reported = 0 }
            if blocked >= reported + stall {
                reported = blocked
                log.fault("Main thread blocked for \(blocked, format: .fixed(precision: 1), privacy: .public) s")
                sample(main)
            }
            let span: TimeInterval = now() - windowStart
            if span >= window {
                if state.late >= busy {
                    log.fault("Main thread late by \(state.late, format: .fixed(precision: 1), privacy: .public) s in the last \(span, format: .fixed(precision: 1), privacy: .public) s")
                    sample(main)
                }
                waiting.withLock { $0.late = 0 }
                windowStart = now()
            }
        }
    }

    private static func sample(_ main: pthread_t) {
        watchdogCount = 0
        pthread_kill(main, SIGUSR2)
        Thread.sleep(forTimeInterval: 0.2)
        let count: Int32 = watchdogCount
        guard count > 0, let names = backtrace_symbols(watchdogFrames, count) else { return }
        defer { free(names) }
        var lines: [String] = []
        for i in 0..<Int(count) {
            if let name = names[i] { lines.append(String(cString: name)) }
        }
        var index = 0
        while index < lines.count {
            let part: String = lines[index..<min(index + 8, lines.count)].joined(separator: "\n")
            log.fault("\(part, privacy: .public)")
            index += 8
        }
    }
}
#endif
