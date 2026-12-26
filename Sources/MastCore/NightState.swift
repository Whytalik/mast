// Rules of night time: when it starts, how much grace it gives, when apps go to sleep.
import Foundation

public struct NightState: Codable, Equatable {
    public var id: String
    public var left: Int
    public var natural: Bool
    public var graceEnd: Double
    public var pausedUntil: Double

    /// `openWork`: apps may have been in use when the night was noticed (the Mac woke up, or night time was just switched on).
    public static func begin(id: String, now: Double, natural: Bool, openWork: Bool, grace: Double = 60) -> NightState {
        NightState(id: id, left: natural ? 2 : 0, natural: natural,
                   graceEnd: now + (natural || openWork ? grace : 0), pausedUntil: 0)
    }

    public func enforcing(at now: Double) -> Bool { now >= max(graceEnd, pausedUntil) }

    public mutating func postpone(at now: Double) -> Bool {
        guard natural, left > 0, now < graceEnd else { return false }
        left -= 1
        pausedUntil = max(pausedUntil, now) + 300
        graceEnd = pausedUntil + 30
        return true
    }
}

extension NightState {
    public mutating func rest(until: Double, grace: Double = 60) {
        guard pausedUntil < until else { return }
        pausedUntil = until
        graceEnd = until + grace
    }

    public mutating func resume(at now: Double, grace: Double = 60) {
        guard pausedUntil > now else { return }
        pausedUntil = now
        graceEnd = now + grace
    }
}

public func nightId(from: String, to: String, now: Date, calendar: Calendar = .current) -> String {
    var d = now
    if let a = minutes(from), let b = minutes(to), a > b {
        let c = calendar.dateComponents([.hour, .minute], from: now)
        if (c.hour ?? 0) * 60 + (c.minute ?? 0) < b { d = calendar.date(byAdding: .day, value: -1, to: now) ?? now }
    }
    let c = calendar.dateComponents([.year, .month, .day], from: d)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
}
