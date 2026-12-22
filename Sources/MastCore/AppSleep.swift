import Foundation

/// Apps of closed groups. When a group closes, its apps get a short grace; at boot there is none.
public struct AppGate {
    private var since: [String: TimeInterval]?
    public init() {}

    /// `closed`: apps whose group is closed now. Returns those whose grace is over.
    public mutating func due(_ closed: Set<String>, now: TimeInterval, grace: TimeInterval) -> Set<String> {
        let known = since
        since = Dictionary(uniqueKeysWithValues: closed.map { ($0, known == nil ? -.infinity : known![$0] ?? now) })
        return closed.filter { now - since![$0]! >= grace }
    }
}

/// A process. The start time tells it from a later one with the same number.
public struct Proc: Hashable, Codable {
    public var pid: Int32
    public var start: TimeInterval
    public init(pid: Int32, start: TimeInterval) { (self.pid, self.start) = (pid, start) }
}

/// Listed apps are never closed. One that is open is put to sleep (stopped) with everything in it and woken later.
/// One that is only being opened is refused: it has had no time to hold any work.
public struct AppSleep {
    public private(set) var asleep: Set<Proc>
    private var since: [String: TimeInterval] = [:]
    private var seen: [Proc: TimeInterval] = [:]
    /// `asleep`: processes an earlier run of the daemon has stopped.
    public init(asleep: Set<Proc> = []) { self.asleep = asleep }

    public struct Orders: Equatable { public var refuse: Set<Proc> = [], stop: Set<Proc> = [], wake: Set<Proc> = [] }

    /// `running`: processes of each app that must not be used now, also those with none.
    /// `hideTime`: before an app stops, the menu bar app needs a moment to hide its windows.
    public mutating func orders(_ running: [String: Set<Proc>], now: TimeInterval, hideTime: TimeInterval = 3, young: TimeInterval = 10) -> Orders {
        since = Dictionary(uniqueKeysWithValues: running.keys.map { ($0, since[$0] ?? now) })
        var out = Orders()
        for (id, procs) in running {
            // helpers of an app that was already open may start later, so the app is judged as a whole
            if !procs.isEmpty, procs.allSatisfy({ $0.start > since[id]! && now - $0.start < young && !asleep.contains($0) }) { out.refuse.formUnion(procs) }
        }
        let all = running.values.reduce(into: Set<Proc>()) { $0.formUnion($1) }
        seen = Dictionary(uniqueKeysWithValues: all.map { ($0, seen[$0] ?? now) })
        out.wake = asleep.subtracting(all)
        // those already asleep are stopped again in case somebody has woken them
        out.stop = all.subtracting(out.refuse).filter { asleep.contains($0) || now - seen[$0]! >= hideTime }
        asleep = out.stop
        return out
    }
}
