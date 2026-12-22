// Time ranges such as "19:00-21:00". Shared by the app and the daemon.
import Foundation

/// Minutes since midnight for "HH:MM", or nil if it is not a time.
public func minutes(_ s: String) -> Int? {
    let p = s.split(separator: ":")
    guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]) else { return nil }
    return h * 60 + m
}

/// Is the date inside the range? The end is not included; a range may cross midnight.
public func inRange(_ spec: String, _ date: Date, calendar: Calendar = .current) -> Bool {
    let p = spec.split(separator: "-").map { String($0).trimmingCharacters(in: .whitespaces) }
    guard p.count == 2, let a = minutes(p[0]), let b = minutes(p[1]) else { return false }
    let c = calendar.dateComponents([.hour, .minute], from: date)
    let cur = (c.hour ?? 0) * 60 + (c.minute ?? 0)
    return a <= b ? (cur >= a && cur < b) : (cur >= a || cur < b)
}
