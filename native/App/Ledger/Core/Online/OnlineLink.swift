import Foundation
import Network
import Observation
import UIKit
import OnlineLogic

struct LinkNotice: Equatable {
    let id: Int
    let text: String
    let tone: MBEvent.Tone
}

@MainActor
@Observable
final class OnlineLink {
    static let shared = OnlineLink()

    private(set) var quality: LinkQuality = .online
    private(set) var constrained = false
    private(set) var lastOK: Date?
    private(set) var skew = ClockSkew()
    private(set) var notice: LinkNotice?
    private(set) var lowPower = MBMotionContext.shared.lowPower
    private(set) var offlineConfirmed = false
    var probeAllowed = false
    var quiet = false

    @ObservationIgnored private var machine = LinkMachine()
    @ObservationIgnored private var events: MBEventCenter?
    @ObservationIgnored private var foreground = true
    @ObservationIgnored private var offlineSince: Date?
    @ObservationIgnored private var lastToast: Date?
    @ObservationIgnored private var noticeCounter = 0
    @ObservationIgnored private var clockNoted = false
    @ObservationIgnored private var settleTask: Task<Void, Never>?
    @ObservationIgnored private var probeTask: Task<Void, Never>?
    @ObservationIgnored private var probeGeneration = 0
    @ObservationIgnored private var probeFailures = 0
    @ObservationIgnored private var monitor: NWPathMonitor?
    @ObservationIgnored private var watchers: [Task<Void, Never>] = []
    @ObservationIgnored private let holdSeconds: Double
    @ObservationIgnored private var activeSince = Date()
    @ObservationIgnored private var firstProbeFinished = false
    @ObservationIgnored private var confirmedFailures = 0
    @ObservationIgnored private var pathSatisfied = true
    @ObservationIgnored private var requestFailed = false

    init(monitoring: Bool = true, holdSeconds: Double = 1.5) {
        self.holdSeconds = holdSeconds
        guard monitoring else { return }
        let path = NWPathMonitor()
        path.pathUpdateHandler = { [weak self] (p: NWPath) in
            let satisfied: Bool = p.status == .satisfied
            let limited: Bool = p.isConstrained || p.isExpensive
            Task { @MainActor in self?.observe(.path(satisfied: satisfied, constrained: limited)) }
        }
        path.start(queue: DispatchQueue(label: "ledger.link", qos: .utility))
        monitor = path
        watchers = [
            Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification) { self?.observe(.foreground) }
            },
            Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: UIApplication.willResignActiveNotification) { self?.observe(.background) }
            },
            Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: .NSProcessInfoPowerStateDidChange) {
                    self?.lowPower = MBMotionContext.shared.lowPower
                }
            }
        ]
    }

    var serverNow: Date { Date(timeIntervalSince1970: skew.serverTime(phoneNow: Date().timeIntervalSince1970)) }
    var isUsable: Bool { quality != .offline }
    var canWrite: Bool { quality == .online || quality == .slow }

    func attach(_ center: MBEventCenter) { events = center }

    static func force(_ q: LinkQuality) {
        guard TestHooks.shared.urlsAllowed else { return }
        shared.quality = q
        shared.offlineConfirmed = q == .offline
    }

    private var pinnedOffline = false

    static func pinOffline() {
        guard TestHooks.shared.urlsAllowed else { return }
        shared.pinnedOffline = true
        shared.quality = .offline
        shared.offlineConfirmed = true
    }

    func observe(_ o: LinkObservation) {
        if pinnedOffline { quality = .offline; return }
        switch o {
        case .foreground:
            foreground = true
            activeSince = Date()
        case .background: foreground = false
        case .reply:
            lastOK = Date()
            requestFailed = false
        case .failure: requestFailed = true
        case .path(let satisfied, _): pathSatisfied = satisfied
        default: break
        }
        let before: LinkQuality = machine.quality
        let after: LinkQuality = machine.observe(o)
        if machine.constrained != constrained { constrained = machine.constrained }
        if after != before || after != quality {
            quality = after
            settle(after)
        }
        updateProbe()
        confirmOffline()
    }

    private func recordProbe(ok: Bool) {
        firstProbeFinished = true
        confirmedFailures = ok ? 0 : confirmedFailures + 1
        confirmOffline()
    }

    private func confirmOffline() {
        guard !pinnedOffline else { return }
        guard quality == .offline else {
            firstProbeFinished = false
            confirmedFailures = 0
            if offlineConfirmed { offlineConfirmed = false }
            return
        }
        let evidence = OfflineEvidence(firstProbeFinished: firstProbeFinished, failedProbes: confirmedFailures, pathSatisfied: pathSatisfied, requestFailed: requestFailed, secondsSinceActive: Date().timeIntervalSince(activeSince))
        let verdict: Bool = OfflineVerdict.confirmed(evidence)
        if verdict != offlineConfirmed { offlineConfirmed = verdict }
    }

    func sample(serverNow: Double, sentAt: Date, receivedAt: Date) {
        skew.sample(serverNow: serverNow, sentAt: sentAt.timeIntervalSince1970, receivedAt: receivedAt.timeIntervalSince1970)
        guard skew.isOff, !clockNoted else { return }
        clockNoted = true
        emit(id: "link.clock", text: "Your phone's clock is \(skew.minutesOff) minutes off. Countdowns follow the server.", tone: .info, limited: false)
    }

    private func settle(_ state: LinkQuality) {
        settleTask?.cancel()
        if state == .offline, offlineSince == nil {
            offlineSince = Date()
        }
        guard state != .reconnecting else { return }
        settleTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: UInt64(self.holdSeconds * 1e9))
            guard !Task.isCancelled, self.quality == state else { return }
            self.announce(state)
        }
    }

    private func announce(_ state: LinkQuality) {
        switch state {
        case .slow:
            offlineSince = nil
            emit(id: "link.slow", text: "Slow connection. Actions may take a moment.", tone: .info)
        case .offline:
            emit(id: "link.offline", text: "You are offline. Bids and purchases need a connection.", tone: .warn)
        case .online:
            let away: Double = offlineSince.map { Date().timeIntervalSince($0) } ?? 0
            offlineSince = nil
            guard away > 5 else { return }
            emit(id: "link.online", text: "Back online.", tone: .good)
        case .reconnecting:
            break
        }
    }

    private func emit(id: String, text: String, tone: MBEvent.Tone, limited: Bool = true) {
        guard !quiet else { return }
        let now = Date()
        if limited, let last = lastToast, now.timeIntervalSince(last) < 20 { return }
        if limited { lastToast = now }
        noticeCounter += 1
        notice = LinkNotice(id: noticeCounter, text: text, tone: tone)
        events?.post(MBEvent(id: id, level: .toast, family: .decision, title: "", text: text, feel: nil, sound: .toast, tone: tone))
    }

    private var wantsProbe: Bool { probeAllowed && foreground && (quality == .offline || quality == .reconnecting) }

    private func updateProbe() {
        if !wantsProbe {
            probeTask?.cancel()
            probeTask = nil
            probeFailures = 0
            return
        }
        guard probeTask == nil else { return }
        probeGeneration += 1
        let generation: Int = probeGeneration
        probeTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.wantsProbe, self.probeGeneration == generation else { break }
                let started = Date()
                let ok: Bool = await self.probe()
                guard !Task.isCancelled, self.probeGeneration == generation else { break }
                self.recordProbe(ok: ok)
                if ok {
                    self.observe(.reply(seconds: Date().timeIntervalSince(started)))
                    break
                }
                self.probeFailures += 1
                self.observe(.failure(connect: true))
                let wait: Double = LinkMachine.probeDelay(failures: self.probeFailures, random: .random(in: 0...1))
                try? await Task.sleep(nanoseconds: UInt64(wait * 1e9))
            }
            guard let self, self.probeGeneration == generation else { return }
            self.probeTask = nil
        }
    }

    func retry() async {
        let ok: Bool = await probe()
        recordProbe(ok: ok)
        if ok { observe(.reply(seconds: 0.1)) } else { observe(.failure(connect: true)) }
    }

    func probe() async -> Bool {
        guard let base = OnlineConfig.projectURL else { return false }
        var request = URLRequest(url: base.appendingPathComponent("auth/v1/health"))
        request.httpMethod = "HEAD"
        request.timeoutInterval = OfflineVerdict.probeTimeout
        request.setValue(OnlineConfig.publishableKey, forHTTPHeaderField: "apikey")
        guard let (_, response) = try? await URLSession.shared.data(for: request), let http = response as? HTTPURLResponse else { return false }
        return http.statusCode < 500
    }
}
