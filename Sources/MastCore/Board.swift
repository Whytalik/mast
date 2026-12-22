// What happens next: the rows of the board on the Overview tab.
import Foundation

public struct BoardEvent: Equatable, Identifiable {
    public enum Kind: String { case rest, free, open, close, warning, night, morning }
    public var date: Date
    public var kind: Kind
    public var title: String
    public var detail: String
    public var until: Date?
    /// Stable while the event moves in time, so a row slides instead of disappearing.
    public var id: String
}

/// Host names out of whatever was typed or pasted: addresses, commas, new lines.
public func hosts(from text: String) -> [String] {
    var seen = Set<String>()
    return text.components(separatedBy: CharacterSet(charactersIn: ", \n\t;")).compactMap { raw in
        var h = raw.lowercased()
        for pre in ["https://", "http://"] where h.hasPrefix(pre) { h.removeFirst(pre.count) }
        h = String(h.prefix { $0 != "/" && $0 != ":" && $0 != "?" })
        if h.hasPrefix("www.") { h.removeFirst(4) }
        if !h.allSatisfy(\.isASCII), let e = URLComponents(string: "http://" + h)?.encodedHost { h = e }   // names in other alphabets
        return validHost(h) && h.contains(".") && seen.insert(h).inserted ? h : nil
    }
}

/// Events of the next 24 hours, soonest first. `due` is the next break, nil if the timer is not running.
/// `offUntil`: blocking is off until then, so nothing opens, closes or falls asleep before.
public func boardEvents(_ c: MastConfig, now: Date, due: Date?, offUntil: Date? = nil, calendar: Calendar = .current) -> [BoardEvent] {
    guard c.setupDone else { return [] }
    let start = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 60).rounded(.down) * 60)
    let times = (0...1440).map { start.addingTimeInterval(Double($0) * 60) }
    func changes(_ f: (Date) -> Bool) -> [(at: Date, on: Bool, until: Date?)] {
        var out: [(Date, Bool)] = [], last = f(times[0])
        for t in times.dropFirst() { let v = f(t); if v != last { out.append((t, v)); last = v } }
        return out.enumerated().map { i, e in (e.0, e.1, i + 1 < out.count ? out[i + 1].0 : nil) }
    }
    var events: [BoardEvent] = []

    for e in changes({ c.isFree($0, calendar: calendar) }) where e.on {
        events.append(BoardEvent(date: e.at, kind: .free, title: "Free time", detail: "No breaks", until: e.until, id: "free"))
    }
    var opening: [Date: ([String], Date?)] = [:], closing: [Date: [String]] = [:]
    for g in c.groups where g.enabled && !(g.domains.isEmpty && g.apps.isEmpty) {
        for e in changes({ g.blocked(at: $0, free: c.free, calendar: calendar) }) {
            if e.on { closing[e.at, default: []].append(g.name) } else { opening[e.at, default: ([], e.until)].0.append(g.name) }
        }
    }
    for (t, v) in opening { events.append(BoardEvent(date: t, kind: .open, title: v.0.joined(separator: ", "), detail: "Opens", until: v.1, id: "open" + v.0.joined())) }
    for (t, v) in closing { events.append(BoardEvent(date: t, kind: .close, title: v.joined(separator: ", "), detail: "Closes", until: nil, id: "close" + v.joined())) }

    for e in changes({ c.night.active(at: $0, calendar: calendar) }) {
        if e.on {
            let n = c.night.apps.count
            let warn = e.at.addingTimeInterval(-300)
            if warn > now { events.append(BoardEvent(date: warn, kind: .warning, title: "Night warning", detail: "Finish what is open", until: nil, id: "warning")) }
            events.append(BoardEvent(date: e.at, kind: .night, title: "Night", detail: n == 1 ? "1 app sleeps" : "\(n) apps sleep", until: e.until, id: "night"))
        } else {
            events.append(BoardEvent(date: e.at, kind: .morning, title: "Morning", detail: "Apps wake up", until: nil, id: "morning"))
        }
    }
    if var t = due {
        for i in 0..<2 {
            if c.breaksRun(at: t, calendar: calendar), !c.night.active(at: t, calendar: calendar) {
                events.append(BoardEvent(date: t, kind: .rest, title: "Break", detail: "\(c.rest) min", until: nil, id: "rest\(i)"))
            }
            t = t.addingTimeInterval(Double(c.work + c.rest) * 60)
        }
    }
    if let off = offUntil, off > now {
        events.removeAll { $0.date < off && $0.kind != .rest && $0.kind != .free }
        events.append(BoardEvent(date: off, kind: .close, title: "Blocks and breaks", detail: "Back on", until: nil, id: "blocking"))
    }
    let order: [BoardEvent.Kind] = [.warning, .rest, .free, .open, .close, .night, .morning]
    return events.sorted { ($0.date, order.firstIndex(of: $0.kind)!) < ($1.date, order.firstIndex(of: $1.kind)!) }
}
