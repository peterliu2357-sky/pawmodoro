import Foundation

/// One minute, repeated from the same Rest epoch on every display. A rep
/// includes a pause at either end so there's time to follow along.
public struct RestRoutine: Equatable, Sendable {
    public enum Move: Sendable { case drink, squat, pushup, breathe, ready }
    public let move: Move
    public let phase: Double
    /// Ease out of the seated pose once per set, not on every repetition.
    public let stance: Double
    public var bow: Double { move == .pushup ? stance : 0 }
    public var hydration: Double { move == .drink ? stance : 0 }
    /// Three licks while the muzzle is down. A ripple starts at contact and
    /// decays within the same lick; held poses have a still water surface.
    public let tongue: Double
    public let ripple: Double

    public init(elapsed: TimeInterval, completed: Bool, reduced: Bool) {
        let t = max(0, elapsed).truncatingRemainder(dividingBy: 60)
        if completed {
            (move, phase) = (.ready, 0)
        } else {
            switch t {
            case 0..<10: (move, phase) = (.drink, reduced ? 0.5 : t.remainderPhase(5))
            case 20..<32: (move, phase) = (.squat, reduced ? 0.5 : (t - 20).remainderPhase(4))
            case 40..<52: (move, phase) = (.pushup, reduced ? 0.5 : (t - 40).remainderPhase(4))
            default: (move, phase) = (.breathe, 0)
            }
        }
        let local = t - (move == .drink ? 0 : move == .squat ? 20 : 40)
        let edge = min(local, (move == .drink ? 10 : 12) - local)
        func ease(_ start: Double, _ end: Double) -> Double {
            let u = reduced ? 1 : min(1, max(0, (edge - start) / (end - start)))
            return u * u * (3 - 2 * u)
        }
        if move == .drink && !reduced && (0.32..<0.68).contains(phase) {
            let lap = ((phase - 0.32) / 0.12).truncatingRemainder(dividingBy: 1)
            tongue = min(1, min(lap / 0.38, (1 - lap) / 0.44))
            ripple = max(0, (lap - 0.38) / 0.62)
        } else {
            tongue = 0
            ripple = 0
        }
        switch move {
        case .drink: stance = ease(0, 0.47)
        case .squat: stance = ease(0, 0.55)
        case .pushup: stance = ease(0, 0.84)
        default: stance = 0
        }
    }
}

private extension Double {
    func remainderPhase(_ period: Double) -> Double {
        truncatingRemainder(dividingBy: period) / period
    }
}
