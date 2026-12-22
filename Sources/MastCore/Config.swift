// The settings model (blocks.json). The app edits it, the daemon validates and stores it.
// Reading is forgiving: a missing or broken field gets its default, so older files keep working.
import Foundation

public let allDays = [1, 2, 3, 4, 5, 6, 7]   // Monday is 1

/// Apps Mast must never touch. Compared in lowercase.
public let protectedApps: Set<String> = ["com.apple.finder", "com.apple.loginwindow", "com.apple.dock", "com.apple.systemuiserver",
                                         "com.apple.windowserver", "com.apple.systempreferences", "app.mast.mast"]

public func weekday(_ date: Date, calendar: Calendar = .current) -> Int {
    (calendar.component(.weekday, from: date) + 5) % 7 + 1
}

public func validRange(_ s: String) -> Bool {
    let p = s.split(separator: "-").map { String($0).trimmingCharacters(in: .whitespaces) }
    return p.count == 2 && p.allSatisfy { validTime($0) != nil }
}

/// "7:05" becomes "07:05"; nil if it is not a time of day.
public func validTime(_ s: String?) -> String? {
    guard let s, s.range(of: #"^\d{1,2}:\d{2}$"#, options: .regularExpression) != nil,
          let m = minutes(s), m < 24 * 60, m % 60 == Int(s.suffix(2)) else { return nil }
    return String(format: "%02d:%02d", m / 60, m % 60)
}

public func validHost(_ s: String) -> Bool {
    !s.isEmpty && s.count < 254 && s.allSatisfy { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "." || $0 == "-" }
}

private func validDays(_ d: [Int]) -> [Int] { Set(d).intersection(allDays).sorted() }

private func validApps(_ apps: [ListedApp]) -> [ListedApp] {
    apps.filter { $0.id.range(of: #"^[A-Za-z0-9._-]{3,100}$"#, options: .regularExpression) != nil && !protectedApps.contains($0.id.lowercased()) }
        .map { ListedApp(id: $0.id, name: String($0.name.prefix(60))) }
}

/// Sites and apps that open and close together.
public struct SiteGroup: Codable, Equatable {
    public var name: String
    public var icon: String?       // name of a symbol; nil: the app picks one
    public var domains: [String]
    public var apps: [ListedApp]   // asleep while the group is closed
    public var allow: [String]     // "free" or ranges during which the group is open
    public var enabled: Bool
    public var days: [Int]         // days on which the group is blocked at all

    public init(name: String, icon: String? = nil, domains: [String], apps: [ListedApp] = [], allow: [String] = [], enabled: Bool = true, days: [Int] = allDays) {
        (self.name, self.icon, self.domains, self.apps) = (name, icon, domains, apps)
        (self.allow, self.enabled, self.days) = (allow, enabled, days)
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        icon = try? c.decode(String.self, forKey: .icon)
        domains = (try? c.decode([String].self, forKey: .domains)) ?? []
        apps = (try? c.decode([ListedApp].self, forKey: .apps)) ?? []
        allow = (try? c.decode([String].self, forKey: .allow)) ?? []
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? true
        days = (try? c.decode([Int].self, forKey: .days)) ?? allDays
    }

    public func blocked(at date: Date, free: [String], calendar: Calendar = .current) -> Bool {
        guard enabled, days.contains(weekday(date, calendar: calendar)) else { return false }
        return !allow.flatMap { $0 == "free" ? free : [$0] }.contains { inRange($0, date, calendar: calendar) }
    }
}

public struct ListedApp: Codable, Equatable {
    public var id: String
    public var name: String
    public init(id: String, name: String) { (self.id, self.name) = (id, name) }
}

public struct NightConfig: Codable, Equatable {
    public var enabled: Bool
    public var from: String
    public var to: String
    public var days: [Int]         // evenings on which night time begins
    public var apps: [ListedApp]

    public init(enabled: Bool = false, from: String = "21:00", to: String = "06:00", days: [Int] = allDays, apps: [ListedApp] = []) {
        (self.enabled, self.from, self.to, self.days, self.apps) = (enabled, from, to, days, apps)
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? false
        from = (try? c.decode(String.self, forKey: .from)) ?? "21:00"
        to = (try? c.decode(String.self, forKey: .to)) ?? "06:00"
        days = (try? c.decode([Int].self, forKey: .days)) ?? allDays
        apps = (try? c.decode([ListedApp].self, forKey: .apps)) ?? []
    }

    /// The hours after midnight belong to the evening before, also when the night only begins then.
    public func active(at date: Date, calendar: Calendar = .current) -> Bool {
        guard enabled, inRange("\(from)-\(to)", date, calendar: calendar), let a = minutes(from), let b = minutes(to) else { return false }
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let afterMidnight = a > b ? (c.hour ?? 0) * 60 + (c.minute ?? 0) < b : a < 12 * 60
        let today = weekday(date, calendar: calendar)
        return days.contains(afterMidnight ? (today + 5) % 7 + 1 : today)
    }
}

public struct MastConfig: Codable, Equatable {
    public var setupDone: Bool     // false only in the default file: nothing is limited before the first launch is finished
    public var work: Int
    public var rest: Int
    public var breakDays: [Int]
    public var free: [String]
    public var adult: Bool
    public var groups: [SiteGroup]
    public var night: NightConfig

    public init(setupDone: Bool = true, work: Int = 50, rest: Int = 10, breakDays: [Int] = allDays, free: [String] = ["19:00-21:00"],
                adult: Bool = false, groups: [SiteGroup] = [], night: NightConfig = NightConfig()) {
        (self.setupDone, self.work, self.rest, self.breakDays) = (setupDone, work, rest, breakDays)
        (self.free, self.adult, self.groups, self.night) = (free, adult, groups, night)
    }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        setupDone = (try? c.decode(Bool.self, forKey: .setupDone)) ?? true
        work = (try? c.decode(Int.self, forKey: .work)) ?? 50
        rest = (try? c.decode(Int.self, forKey: .rest)) ?? 10
        breakDays = (try? c.decode([Int].self, forKey: .breakDays)) ?? allDays
        free = (try? c.decode([String].self, forKey: .free)) ?? ["19:00-21:00"]
        adult = (try? c.decode(Bool.self, forKey: .adult)) ?? true
        groups = (try? c.decode([SiteGroup].self, forKey: .groups)) ?? []
        night = (try? c.decode(NightConfig.self, forKey: .night)) ?? NightConfig()
    }

    public static func read(_ data: Data?) -> MastConfig? { data.flatMap { try? JSONDecoder().decode(MastConfig.self, from: $0) } }

    public func encoded() -> Data? {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try? e.encode(self)
    }

    /// Only what the daemon may store. Everything the app sends goes through here.
    public func sanitized() -> MastConfig {
        var c = self
        c.work = min(max(work, 10), 180)
        c.rest = min(max(rest, 1), 60)
        c.breakDays = validDays(breakDays)
        c.free = free.filter(validRange)
        c.groups = groups.map { g in
            var g = g
            g.name = String(g.name.prefix(60))
            if g.icon?.range(of: #"^[a-z0-9.]{1,40}$"#, options: .regularExpression) == nil { g.icon = nil }
            g.domains = g.domains.map { $0.lowercased().trimmingCharacters(in: .whitespaces) }.filter(validHost)
            g.allow = g.allow.filter { $0 == "free" || validRange($0) }
            g.days = validDays(g.days)
            g.apps = validApps(g.apps)
            return g
        }
        c.night.from = validTime(night.from) ?? "21:00"
        c.night.to = validTime(night.to) ?? "06:00"
        c.night.days = validDays(night.days)
        c.night.apps = validApps(night.apps)
        return c
    }

    /// The hosts file has no wildcards, so the usual side doors of a site are closed by name.
    static let commonSubdomains = ["www", "m", "mobile", "old", "new", "web", "app"]

    public func blockedDomains(at date: Date, calendar: Calendar = .current) -> [String] {
        guard setupDone else { return [] }
        let hosts = groups.filter { $0.blocked(at: date, free: free, calendar: calendar) }.flatMap(\.domains).filter(validHost)
        return Set(hosts.flatMap { h in h.hasPrefix("www.") ? [h] : [h] + Self.commonSubdomains.map { $0 + "." + h } }.filter(validHost)).sorted()
    }

    /// Sites closed at all hours, for browser policies: those cover subdomains by themselves. Browsers read a policy
    /// again only every 15 minutes or so, so a site with open hours would stay closed after its group has opened.
    public var alwaysBlockedSites: [String] {
        guard setupDone else { return [] }
        return Set(groups.filter { $0.enabled && $0.allow.isEmpty && Set($0.days).isSuperset(of: allDays) }.flatMap(\.domains).filter(validHost)
            .map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 }).sorted()
    }

    /// Apps whose group is closed; the names are for messages.
    public func blockedApps(at date: Date, calendar: Calendar = .current) -> [ListedApp] {
        guard setupDone else { return [] }
        return groups.filter { !$0.apps.isEmpty && $0.blocked(at: date, free: free, calendar: calendar) }.flatMap(\.apps)
            .filter { !protectedApps.contains($0.id.lowercased()) }
    }

    /// Until when an app may not be used; nil if it may be used now or not within a day.
    public func asleepUntil(_ id: String, now: Date, calendar: Calendar = .current) -> Date? {
        let id = id.lowercased(), start = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 60).rounded(.down) * 60)
        return (1...1440).lazy.map { start.addingTimeInterval(Double($0) * 60) }.first { t in
            !self.blockedApps(at: t, calendar: calendar).contains { $0.id.lowercased() == id }
                && !(self.night.active(at: t, calendar: calendar) && self.night.apps.contains { $0.id.lowercased() == id })
        }
    }

    public func isFree(_ date: Date, calendar: Calendar = .current) -> Bool { free.contains { inRange($0, date, calendar: calendar) } }

    /// Does the break timer run at this moment (night is decided by the daemon)?
    public func breaksRun(at date: Date, calendar: Calendar = .current) -> Bool {
        setupDone && breakDays.contains(weekday(date, calendar: calendar)) && !isFree(date, calendar: calendar)
    }
}
