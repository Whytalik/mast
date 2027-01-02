import Foundation

/// When to remind someone to rest their eyes: time at the screen since the last rest, a break or an absence.
/// Close to a break it stays quiet, the break does the same.
public struct EyeRest {
    static let nearBreak: TimeInterval = 270   // not 300: work and eye rest go in steps of 5 minutes, and a tick is never exactly on time
    private var since: TimeInterval?
    public init(since: TimeInterval? = nil) { self.since = since }

    /// `runs` is false when nothing should remind now; the time then starts again. `waits` only holds the reminder back.
    public mutating func due(now: TimeInterval, every: TimeInterval, runs: Bool, waits: Bool, breakIn: TimeInterval) -> Bool {
        guard runs else { since = nil; return false }
        guard let s = since, s <= now else { since = now; return false }
        guard now - s >= every, !waits, breakIn >= Self.nearBreak else { return false }
        since = now
        return true
    }
}
