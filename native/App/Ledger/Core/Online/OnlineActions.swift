import Foundation
import Observation
import GameCore
import OnlineLogic
import Businesses
import Simulation

struct WriteSpec {
    var op: String
    var args: [String: JSONScalar]
    var label: String
    var scope: String
    var overlay: Overlay.Kind?
    var expect: (table: String, id: String, rev: Int)?
    var key: String?
    var call: (@Sendable () async throws -> JSONValue)? = nil

    var wireArgs: [String: JSONScalar] {
        var out: [String: JSONScalar] = args
        if let e = expect {
            out["expect_table"] = .string(e.table)
            out["expect_id"] = .string(e.id)
            out["expect_rev"] = .number(Double(e.rev))
        }
        return out
    }
}

enum WriteResult: Equatable {
    case done(RunOnceResult)
    case rolledBack(Voice)
    case pending(key: String)
}

@MainActor @Observable
final class OnlineActions {
    static let shared = OnlineActions(service: OnlineBackend.shared)

    private(set) var ledger = OverlayLedger()
    private(set) var leaseHeldElsewhere = false

    @ObservationIgnored let service: any OnlineWriteService
    @ObservationIgnored let link: OnlineLink
    @ObservationIgnored var toast: (@MainActor (MBEvent) -> Void)?
    @ObservationIgnored var refuseFeedback: @MainActor () -> Void = { MBHaptics.play(.refuse); MBSound.play(.refuse) }
    @ObservationIgnored var device: @MainActor () -> String = { DeviceIdentity.current }
    @ObservationIgnored private let sleep: @Sendable (Double) async -> Void
    @ObservationIgnored private let clock: @MainActor () -> Double
    @ObservationIgnored private var accountID: String?
    @ObservationIgnored private var unknown: [String: String] = [:]
    @ObservationIgnored private var undos: [String: () -> Void] = [:]
    @ObservationIgnored private var watchers: [String: Task<Void, Never>] = [:]

    static let unknownPoll: Double = 15
    static let unknownBudget: Double = 600
    static let attempts = 5

    init(service: any OnlineWriteService, link: OnlineLink = .shared,
         sleep: @escaping @Sendable (Double) async -> Void = { (s: Double) async -> Void in try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) },
         clock: @escaping @MainActor () -> Double = { Date().timeIntervalSince1970 }) {
        self.service = service
        self.link = link
        self.sleep = sleep
        self.clock = clock
    }

    func makeKey() -> String { RequestKey.make() }

    func isPending(scope: String) -> Bool { ledger.isPending(scope: scope) }

    func perform(_ spec: WriteSpec, apply: (() -> Void)? = nil, undo: (() -> Void)? = nil) async -> WriteResult {
        if AccountGate.shared.stops(AccountNeeds.action(op: spec.op)) { return .rolledBack(ConflictVoice.transport(.signedOut)) }
        let reused: String? = unknown[spec.scope]
        let key: String = reused ?? spec.key ?? RequestKey.make()
        if reused == nil {
            if !link.canWrite { return .rolledBack(ConflictVoice.transport(.offline)) }
            ledger.begin(Overlay(id: key, scope: spec.scope, kind: spec.overlay ?? .mark("sending"), startedAt: clock()))
            apply?()
            if let undo { undos[key] = undo }
        }
        switch await attempt(spec.op, spec.wireArgs, key: key, call: spec.call) {
        case .success(let result):
            finish(key, scope: spec.scope)
            return .done(result)
        case .refused(let why):
            let refused: (key: String, voice: Voice) = Self.refusal(why, context: .none)
            let voice: Voice = refused.voice
            if refused.key == "other_device" { await claim() }
            if voice.rollBack {
                rollBack(key, scope: spec.scope, voice: voice)
                return .rolledBack(voice)
            }
            finish(key, scope: spec.scope)
            return .done(RunOnceResult(replayed: nil, raw: .null))
        case .signedOut:
            let voice: Voice = ConflictVoice.transport(.signedOut)
            rollBack(key, scope: spec.scope, voice: voice)
            return .rolledBack(voice)
        case .transport:
            unknown[spec.scope] = key
            watch(key, scope: spec.scope)
            return .pending(key: key)
        }
    }

    func settleRequestHolds(_ store: GameStore) async {
        guard let e = store.engine else { return }
        let held: [String] = PlayerInventory.holds(e.state).keys.filter { (id: String) -> Bool in id.hasPrefix("req-") }.sorted()
        for hold in held {
            let key: String = String(hold.dropFirst(4))
            guard ledger.all.allSatisfy({ (o: Overlay) -> Bool in o.id != key }), unknown.values.allSatisfy({ (k: String) -> Bool in k != key }) else { continue }
            guard let status = try? await service.requestStatus(key: key) else { continue }
            let dealID: String = status.result?["id"].string ?? ""
            if status.done, !dealID.isEmpty {
                store.act { (g: inout GameEngine) in g.renameDealHold(from: hold, to: dealID) }
            } else if !status.done {
                store.act { (g: inout GameEngine) in g.releaseDealHold(dealID: hold) }
            }
        }
    }

    func waitForWatcher(key: String) async { await watchers[key]?.value }

    func claim(takeover: Bool = false) async {
        let mine: String = device()
        guard let claimed = try? await service.claimDevice(mine, takeover: takeover) else { return }
        leaseHeldElsewhere = claimed.holder != mine
    }

    func bind(accountID id: String, toast sink: (@MainActor (MBEvent) -> Void)?) {
        toast = sink
        guard accountID != id else { return }
        accountID = id
    }

    func signOut() {
        accountID = nil
        ledger = OverlayLedger()
        unknown = [:]
        undos = [:]
        for t in watchers.values { t.cancel() }
        watchers = [:]
        leaseHeldElsewhere = false
    }

    private enum Attempt {
        case success(RunOnceResult), refused(String), signedOut, transport
    }

    private func attempt(_ op: String, _ args: [String: JSONScalar], key: String, call: (@Sendable () async throws -> JSONValue)?) async -> Attempt {
        for n in 0..<Self.attempts {
            do {
                if let call { return .success(RunOnceResult(replayed: nil, raw: try await call())) }
                return .success(try await service.runOnce(key: key, op: op, args: args, device: device()))
            } catch OnlineError.rejected(let why) {
                return .refused(why)
            } catch OnlineError.notSignedIn {
                return .signedOut
            } catch let e as OnlineError {
                switch e {
                case .offline, .timedOut, .busy: break
                default: return .refused(e.errorDescription ?? "")
                }
            } catch {}
            if n < Self.attempts - 1 { await sleep(Backoff.write.delay(attempt: n, random: Double.random(in: 0...1))) }
        }
        return .transport
    }

    private func finish(_ key: String, scope: String) {
        unknown[scope] = nil
        undos[key] = nil
        ledger.confirm(key)
    }

    private func rollBack(_ key: String, scope: String, voice: Voice) {
        unknown[scope] = nil
        undos.removeValue(forKey: key)?()
        _ = ledger.rollBack(key, reason: voice.text)
        post(voice.text, tone: voice.tone)
    }

    private func post(_ text: String, tone: Tone) {
        toast?(MBEvent.toast(text, tone: Self.eventTone(tone)))
        refuseFeedback()
    }

    private func watch(_ key: String, scope: String) {
        guard watchers[key] == nil else { return }
        watchers[key] = Task { [weak self] in
            var waited: Double = 0
            while waited < Self.unknownBudget, !Task.isCancelled {
                guard let me = self else { return }
                await me.sleep(Self.unknownPoll)
                waited += Self.unknownPoll
                guard me.unknown[scope] == key else { me.watchers[key] = nil; return }
                if let status = try? await me.service.requestStatus(key: key), status.done {
                    me.finish(key, scope: scope)
                    me.watchers[key] = nil
                    return
                }
            }
            guard let me = self, me.unknown[scope] == key else { return }
            me.rollBack(key, scope: scope, voice: ConflictVoice.transport(.unknownOutcome))
            me.watchers[key] = nil
        }
    }

    private static func refusal(_ why: String, context: ConflictContext) -> (key: String, voice: Voice) {
        let known: String? = ConflictVoice.knownKeys.first { (k: String) -> Bool in
            k == why || ConflictVoice.voice(serverKey: k, amount: "", context: context).text == why
        }
        guard let key = known else { return (why, Voice(text: why, rollBack: true, refetch: false, retry: false, tone: .warn)) }
        return (key, ConflictVoice.voice(serverKey: key, amount: "", context: context))
    }

    private static func eventTone(_ t: Tone) -> MBEvent.Tone {
        switch t {
        case .good: return .good
        case .warn: return .warn
        case .bad: return .bad
        case .info: return .info
        }
    }
}
