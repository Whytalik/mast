namespace Mast.Core;

public enum EventKind { Rest, Free, Open, Close }

public sealed record BoardEvent(DateTimeOffset Date, EventKind Kind, string Title, string Detail, DateTimeOffset? Until = null);

/// What happens in the next 24 hours, as in Sources/MastCore/Board.swift.
public static class Board
{
    public static List<BoardEvent> Events(MastConfig c, DateTimeOffset now, DateTimeOffset? due, DateTimeOffset? offUntil = null, TimeZoneInfo? zone = null)
    {
        if (!c.SetupDone) return [];
        zone ??= TimeZoneInfo.Local;
        var start = now.AddTicks(-(now.Ticks % TimeSpan.TicksPerMinute));
        var times = Enumerable.Range(0, 1441).Select(i => TimeZoneInfo.ConvertTime(start.AddMinutes(i), zone)).ToList();
        List<(DateTimeOffset At, bool On, DateTimeOffset? Until)> Changes(Func<DateTimeOffset, bool> f)
        {
            var all = new List<(DateTimeOffset At, bool On)>();
            var last = f(times[0]);
            foreach (var t in times.Skip(1)) if (f(t) is var v && v != last) { all.Add((t, v)); last = v; }
            return [.. all.Select((e, i) => (e.At, e.On, i + 1 < all.Count ? all[i + 1].At : (DateTimeOffset?)null))];
        }

        var events = new List<BoardEvent>();
        foreach (var e in Changes(c.IsFree).Where(e => e.On)) events.Add(new(e.At, EventKind.Free, "Free time", "No breaks", e.Until));

        var changes = c.Groups.Where(g => g.Enabled && g.Domains.Count > 0).SelectMany(g => Changes(t => g.Blocked(t, c.Free)).Select(e => (g.Name, e.At, e.On, e.Until)));
        foreach (var same in changes.GroupBy(e => (e.At, e.On)))
        {
            var names = string.Join(", ", same.Select(e => e.Name));
            events.Add(same.Key.On ? new(same.Key.At, EventKind.Close, names, "Closes") : new(same.Key.At, EventKind.Open, names, "Opens", same.First().Until));
        }

        for (var i = 0; due != null && i < 2; i++)
        {
            var t = TimeZoneInfo.ConvertTime(due.Value.AddMinutes(i * (c.Work + c.Rest)), zone);
            if (c.BreaksRun(t)) events.Add(new(t, EventKind.Rest, "Break", $"{c.Rest} min"));
        }
        if (offUntil is { } off && off > now)
        {
            events.RemoveAll(e => e.Date < off && e.Kind is (EventKind.Open or EventKind.Close));
            events.Add(new(off, EventKind.Close, "Blocks and breaks", "Back on"));
        }
        return [.. events.OrderBy(e => e.Date).ThenBy(e => e.Kind)];
    }
}
