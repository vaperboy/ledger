import Foundation
import Simulation

struct BoxCinema: Equatable {
    struct Frame: Equatable {
        var tilt: Double = 0
        var sway: Double = 0
        var hop: Double = 0
        var squash: Double = 0
        var pop: Double = 0
        var charge: Double = 0
        var lid: Double = 0
        var flare: Double = 0
        var flareSize: Double = 0
        var boxGone: Double = 0
        var item: Double = 0
        var itemY: Double = 0
        var itemScale: Double = 1
        var landed: Bool = false
        var burst: Double = -1
    }

    static let settle: Double = 0.12
    static let mouth: Double = 0.08
    static let peak: Double = -0.26
    static let fade: Double = 0.6

    var rarity: BoxRarity
    var reduced: Bool = false
    var filmLead: Double? = nil

    private var rank: Int { rarity.rank }
    var windup: Double { filmLead ?? [0.4, 0.55, 0.75, 1.0][rank] }
    var burstAt: Double { windup }
    var riseAt: Double { burstAt + 0.2 }
    var peakAt: Double { burstAt + 0.95 }
    var landAt: Double { burstAt + 1.35 }
    var length: Double { reduced ? Self.fade : landAt + 0.3 }
    var flareReach: Double { [1.0, 1.25, 1.55, 1.95][rank] }
    var sparks: Int { [10, 20, 30, 44][rank] }
    var rays: Bool { rank >= 2 }
    var screenFlash: Bool { rank >= 3 }

    static func waiting(_ w: Double, reduced: Bool, lead: Double, calming: Double) -> Frame {
        var f = Frame()
        guard !reduced else { return f }
        let build: Double = smooth(w / lead)
        let amp: Double = (1.2 + 2.0 * build) * (1 - smooth(calming))
        f.tilt = amp * sin(w * 2 * Double.pi * 9)
        f.sway = 0.6 * amp * sin(w * 2 * Double.pi * 11 + 0.7)
        f.hop = abs(sin(w * Double.pi / 0.45)) * 3 * build * (1 - smooth(calming))
        f.charge = 0.25 * build
        return f
    }

    func frame(_ t: Double) -> Frame {
        reduced ? fadeFrame(t) : fullFrame(t)
    }

    private func fadeFrame(_ t: Double) -> Frame {
        var f = Frame()
        f.boxGone = Self.smooth(t / (Self.fade * 0.5))
        f.item = Self.smooth((t - Self.fade * 0.4) / (Self.fade * 0.6))
        f.charge = 0.8 * f.item
        f.landed = t >= Self.fade * 0.4
        return f
    }

    private func fullFrame(_ t: Double) -> Frame {
        var f = Frame()
        let k: Double = Self.clamp(t / windup)
        if t < burstAt {
            let amp: Double = 3 + (5 + 2 * Double(rank)) * k * k
            let rate: Double = 10 + 8 * k
            f.tilt = amp * sin(t * 2 * Double.pi * rate)
            f.sway = 0.7 * amp * sin(t * 2 * Double.pi * (rate + 2) + 0.7)
            f.squash = 0.07 * k
            f.charge = 0.25 + 0.75 * k
            return f
        }
        let b: Double = t - burstAt
        f.burst = b
        f.charge = max(0, 1 - b / 0.5)
        f.pop = 0.1 * sin(Double.pi * Self.clamp(b / 0.22))
        f.lid = Self.easeOut(Self.clamp(b / 0.45))
        f.flare = b < 0.08 ? b / 0.08 : exp(-(b - 0.08) * 3.0)
        f.flareSize = 0.3 + flareReach * Self.easeOut(Self.clamp(b / 0.5))
        f.boxGone = Self.smooth((t - (burstAt + 0.45)) / 0.35)
        f.item = Self.smooth((t - riseAt) / 0.12)
        if t < peakAt {
            let r: Double = Self.easeOut(Self.clamp((t - riseAt) / (peakAt - riseAt)))
            f.itemY = Self.mouth + (Self.peak - Self.mouth) * r
            f.itemScale = 0.25 + 0.85 * r
        } else {
            let l: Double = Self.clamp((t - peakAt) / (landAt - peakAt))
            f.itemY = Self.peak * (1 - l * l)
            f.itemScale = 1.1 - 0.1 * l
            if t >= landAt {
                let s: Double = Self.clamp((t - landAt) / 0.3)
                f.itemScale = 1 - 0.06 * sin(Double.pi * s) * (1 - s)
                f.landed = true
            }
        }
        return f
    }

    static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }

    static func smooth(_ x: Double) -> Double {
        let c: Double = clamp(x)
        return c * c * (3 - 2 * c)
    }

    static func easeOut(_ x: Double) -> Double {
        let c: Double = clamp(x)
        return 1 - (1 - c) * (1 - c) * (1 - c)
    }
}
