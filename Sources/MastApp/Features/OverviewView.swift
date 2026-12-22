import MastCore
import SwiftUI

struct OverviewView: View {
    @ObservedObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            GeometryReader { g in
                let n = max(1, min(model.events.count, Int(g.size.height / 44)))
                VStack(spacing: 0) {
                    if model.events.isEmpty {
                        Panel { Heading("Nothing planned for the next 24 hours", "Turn on breaks, blocks or night time in the other sections.") }
                    }
                    ForEach(model.events.prefix(n)) { e in
                        EventRow(event: e, next: e.id == model.events.first?.id).frame(height: 44)
                            .transition(still ? .identity : .push(from: .bottom))
                    }
                }
                .animation(still ? nil : .easeOut(duration: 0.25), value: model.events.map(\.id))
            }
            .clipped()
            WeekStrip(history: model.history)
        }
    }
}

extension BoardEvent {
    var tint: Color {
        switch kind {
        case .free, .open: Ink.signal
        case .night, .morning, .warning: Ink.night
        case .rest, .close: Ink.text
        }
    }
    var icon: String {
        switch kind {
        case .rest: "cup.and.saucer"
        case .free: "sun.max"
        case .open: "lock.open"
        case .close: "lock"
        case .warning: "bell"
        case .night: "moon"
        case .morning: "sunrise"
        }
    }
}

/// Color sits only in the time: yellow opens, blue belongs to the night.
struct EventRow: View {
    var event: BoardEvent
    var next: Bool
    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: event.icon).font(.system(size: 14)).foregroundStyle(event.tint).frame(width: 34, alignment: .leading).accessibilityHidden(true)
            Text(hhmm(event.date)).font(Face.figure(22)).foregroundStyle(event.tint).frame(width: 72, alignment: .leading)
            Text(event.title).font(Face.text(15, strong: next)).foregroundStyle(Ink.text).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Text(event.detail + (event.until.map { " until " + hhmm($0) } ?? "")).font(Face.text()).foregroundStyle(Ink.soft)
        }
        .frame(maxHeight: .infinity)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .combine)
    }
}

/// Breaks taken, Monday to Sunday, as plain figures: no goal, no score.
struct WeekStrip: View {
    var history: [String: Int]
    var body: some View {
        var cal = Calendar.current; cal.firstWeekday = 2
        let monday = cal.dateInterval(of: .weekOfYear, for: Date())!.start
        let today = weekday(Date())
        return HStack(spacing: 0) {
            Text("This week").font(Face.text(12)).foregroundStyle(Ink.soft).frame(width: 90, alignment: .leading)
            ForEach(allDays, id: \.self) { d in
                let date = cal.date(byAdding: .day, value: d - 1, to: monday)!
                VStack(spacing: 0) {
                    Text(d > today ? "–" : "\(history[dayKey(date)] ?? 0)").font(Face.figure(22))
                        .foregroundStyle(d == today ? Ink.signal : Ink.text)
                    Text(["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"][d - 1]).font(Face.text(11)).foregroundStyle(Ink.soft)
                }
                .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
            }
        }
        .frame(height: 54)
    }
}

func dayKey(_ d: Date) -> String {
    let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: d)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
}
