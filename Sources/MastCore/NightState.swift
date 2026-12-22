// Rules of night time: when it starts, how much grace it gives, when apps go to sleep.
import Foundation

public struct NightState: Codable, Equatable {
    public var id: String          // the date the night began, so one night is one night across midnight
    public var left: Int           // postponements left
    public var natural: Bool       // we saw the night begin; otherwise the Mac was turned on during it
    public var graceEnd: Double
    public var pausedUntil: Double

    /// `openWork`: apps may have been in use when the night was noticed (the Mac woke up, or night time was just switched on).
    public static func begin(id: String, now: Double, natural: Bool, openWork: Bool, grace: Double = 60) -> NightState {
        NightState(id: id, left: natural ? 2 : 0, natural: natural,
                   graceEnd: now + (natural || openWork ? grace : 0), pausedUntil: 0)
    }

    public func enforcing(at now: Double) -> Bool { now >= max(graceEnd, pausedUntil) }

    /// Postpone by 5 minutes. False if it is not allowed any more.
    public mutating func postpone(at now: Double) -> Bool {
        guard natural, left > 0, now < graceEnd else { return false }
        left -= 1
        pausedUntil = max(pausedUntil, now) + 300
        graceEnd = pausedUntil + 30
        return true
    }
}

extension NightState {
    /// Blocking is off until a moment: the apps stay awake until then, and get the usual time to save work after it.
    public mutating func rest(until: Double, grace: Double = 60) {
        guard pausedUntil < until else { return }
        pausedUntil = until
        graceEnd = until + grace
    }
}

/// The date on which the night that contains `now` began.
public func nightId(from: String, to: String, now: Date, calendar: Calendar = .current) -> String {
    var d = now
    if let a = minutes(from), let b = minutes(to), a > b {
        let c = calendar.dateComponents([.hour, .minute], from: now)
        if (c.hour ?? 0) * 60 + (c.minute ?? 0) < b { d = calendar.date(byAdding: .day, value: -1, to: now) ?? now }
    }
    let c = calendar.dateComponents([.year, .month, .day], from: d)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
}
