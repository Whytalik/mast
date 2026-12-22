import Foundation

/// When Mast may ask for support: only somebody it has served for a while, and then rarely.
/// `history` is the number of finished breaks per day, as the overview keeps it for 60 days.
public func maySupportBeAsked(history: [String: Int], last: Date?, now: Date) -> Bool {
    let days = history.values.filter { $0 > 0 }
    guard days.count >= 10, days.reduce(0, +) >= 20 else { return false }
    return last.map { now.timeIntervalSince($0) >= 90 * 86400 } ?? true
}
