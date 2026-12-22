import Foundation

/// A focus session (Pomodoro): four rounds of work with a short rest after each and a long one at the end.
/// It only knows where you are in it; the clock is a `Countdown`.
public struct Focus: Equatable, Sendable {
    public enum Phase: Sendable { case work, rest, longRest }

    public enum Plan: CaseIterable, Sendable {
        case classic, long

        public func minutes(_ phase: Phase) -> Int {
            switch (self, phase) {
            case (.classic, .work): 25
            case (.classic, .rest): 5
            case (.classic, .longRest): 15
            case (.long, .work): 50
            case (.long, .rest): 10
            case (.long, .longRest): 20
            }
        }
    }

    public static let rounds = 4
    public let plan: Plan
    public private(set) var phase = Phase.work
    /// 1…4.
    public private(set) var round = 1
    /// Seconds left when it was paused; nil while it runs or waits for you to start the phase.
    public var paused: TimeInterval?

    public init(_ plan: Plan) { self.plan = plan }

    public var length: TimeInterval { TimeInterval(plan.minutes(phase) * 60) }

    /// The countdown for this phase, from the start or from where it was paused.
    public func countdown(at now: Date) -> Countdown {
        Countdown(duration: length, from: now.addingTimeInterval((paused ?? length) - length))
    }

    /// The phase ran out: moves to the next one. `late`: seconds since it should have ended; well past it, the
    /// Mac was asleep and nobody was focusing, so the round isn't counted and starts over.
    /// Returns whether a round of work was completed.
    public mutating func finish(late: TimeInterval = 0) -> Bool {
        paused = nil
        switch phase {
        case .work:
            guard late < 60 else { return false }
            phase = round == Self.rounds ? .longRest : .rest
            return true
        case .rest: phase = .work; round += 1
        case .longRest: phase = .work; round = 1
        }
        return false
    }
}
