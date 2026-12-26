// How often blocking may be turned off: some hours a day, a few days off a year. A day begins at 04:00.
import Foundation

public struct Pauses: Codable, Equatable {
    public static let limits = 0...5
    public static let daysOffAYear = 5
    public static let newDay = 4

    public var limit = 3
    public var nextLimit: Int?
    public var day = ""
    public var used = 0
    public var daysOff = 0
    public var until = 0.0
    public var length = 3600.0
    public var isDayOff = false

    public init() {}
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ k: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: k)) ?? fallback }
        limit = get(.limit, 3); nextLimit = try? c.decode(Int.self, forKey: .nextLimit)
        day = get(.day, ""); used = get(.used, 0); daysOff = get(.daysOff, 0)
        until = get(.until, 0); length = get(.length, 3600); isDayOff = get(.isDayOff, false)
    }

    public var left: Int { max(0, limit - used) }
    public var daysOffLeft: Int { max(0, Self.daysOffAYear - daysOff) }

    /// The end may not lie further away than the pause was long: then the clock was turned back.
    public func active(at now: Date) -> Bool {
        let t = now.timeIntervalSince1970
        return t < until && until - t <= length
    }

    public static func dayKey(_ now: Date, calendar: Calendar = .current) -> String {
        let early = calendar.component(.hour, from: now) < newDay
        let d = early ? calendar.date(byAdding: .day, value: -1, to: now) ?? now : now
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Only a later day brings new pauses, so switching the time zone to and fro gains nothing.
    /// A day far ahead comes from a wrong clock and is corrected; a clock before 2026 (an empty battery) is not believed.
    public mutating func roll(to now: Date, calendar: Calendar = .current) {
        let today = Self.dayKey(now, calendar: calendar)
        guard today >= "2026" else { return }
        if today > day {
            if today.prefix(4) != day.prefix(4) { daysOff = 0 }
            (day, used, limit, nextLimit) = (today, 0, nextLimit ?? limit, nil)
        } else if day > Self.dayKey(now.addingTimeInterval(2 * 86400), calendar: calendar) { day = today }
    }

    // Each returns what went wrong, or nil.

    public mutating func start(at now: Date, length: Double = 3600, calendar: Calendar = .current) -> String? {
        roll(to: now, calendar: calendar)
        if active(at: now) { return "Blocking is off already." }
        guard left > 0 else { return "No unblocks left today. The next day begins at 04:00." }
        used += 1
        (until, self.length, isDayOff) = (now.timeIntervalSince1970 + length, length, false)
        return nil
    }

    public mutating func startDayOff(at now: Date, calendar: Calendar = .current) -> String? {
        roll(to: now, calendar: calendar)
        if active(at: now), isDayOff { return "Today is a day off already." }
        guard daysOffLeft > 0 else { return "No days off left this year." }
        guard let end = calendar.nextDate(after: now, matching: DateComponents(hour: Self.newDay, minute: 0, second: 0), matchingPolicy: .nextTime) else { return "The day off could not be started." }
        daysOff += 1
        (until, length, isDayOff) = (end.timeIntervalSince1970, end.timeIntervalSince(now), true)
        return nil
    }

    public mutating func end(at now: Date) -> String? {
        guard active(at: now) else { return "Blocking is on already." }
        until = 0; isDayOff = false
        return nil
    }

    public mutating func change(limit new: Int, at now: Date, calendar: Calendar = .current) -> String? {
        roll(to: now, calendar: calendar)
        guard Self.limits.contains(new) else { return "The limit must be 0 to 5." }
        guard nextLimit == nil else { return "The limit was changed today already." }
        guard new != limit else { return "That is the limit already." }
        nextLimit = new
        return nil
    }
}
