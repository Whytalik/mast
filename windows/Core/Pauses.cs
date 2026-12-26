namespace Mast.Core;

/// The same rules as Sources/MastCore/Pauses.swift: some hours a day, a few days off a year. A day begins at 04:00.
public sealed class Pauses
{
    public const int Most = 5, DaysOffAYear = 5, NewDay = 4;

    public int Limit { get; set; } = 3;
    public int? NextLimit { get; set; }
    public string Day { get; set; } = "";
    public int Used { get; set; }
    public int DaysOff { get; set; }
    public long Until { get; set; }
    public long Length { get; set; }
    public bool IsDayOff { get; set; }

    public int Left() => Math.Max(0, Limit - Used);
    public int DaysOffLeft() => Math.Max(0, DaysOffAYear - DaysOff);

    /// The end may not lie further away than the pause was long: then the clock was turned back.
    public bool Active(DateTimeOffset now) => now.ToUnixTimeSeconds() is var t && t < Until && Until - t <= Length;

    public static string DayKey(DateTimeOffset now) => (now.Hour < NewDay ? now.AddDays(-1) : now).ToString("yyyy-MM-dd");

    /// Only a later day brings new pauses, so switching the time zone to and fro gains nothing.
    /// A day far ahead comes from a wrong clock and is corrected; a clock before 2026 (an empty battery) is not believed.
    public bool Roll(DateTimeOffset now)
    {
        var today = DayKey(now);
        if (now.Year < 2026) return false;
        if (string.CompareOrdinal(today, Day) > 0)
        {
            if (Day.Length < 4 || today[..4] != Day[..4]) DaysOff = 0;
            (Day, Used, Limit, NextLimit) = (today, 0, NextLimit ?? Limit, null);
            return true;
        }
        if (string.CompareOrdinal(Day, DayKey(now.AddDays(2))) <= 0) return false;
        Day = today;
        return true;
    }

    // Each returns what went wrong, or null.

    public string? Start(DateTimeOffset now)
    {
        Roll(now);
        if (Active(now)) return "Blocking is off already.";
        if (Left() == 0) return "No unblocks left today. The next day begins at 04:00.";
        Used++;
        (Until, Length, IsDayOff) = (now.ToUnixTimeSeconds() + 3600, 3600, false);
        return null;
    }

    public string? StartDayOff(DateTimeOffset now, TimeZoneInfo? zone = null)
    {
        Roll(now);
        if (Active(now) && IsDayOff) return "Today is a day off already.";
        if (DaysOffLeft() == 0) return "No days off left this year.";
        var end = now.Date.AddDays(now.Hour < NewDay ? 0 : 1).AddHours(NewDay);
        DaysOff++;
        Until = new DateTimeOffset(end, (zone ?? TimeZoneInfo.Local).GetUtcOffset(end)).ToUnixTimeSeconds();
        (Length, IsDayOff) = (Until - now.ToUnixTimeSeconds(), true);
        return null;
    }

    public string? End(DateTimeOffset now)
    {
        if (!Active(now)) return "Blocking is on already.";
        (Until, IsDayOff) = (0, false);
        return null;
    }

    public string? Change(int limit, DateTimeOffset now)
    {
        Roll(now);
        if (limit is < 0 or > Most) return "The limit must be 0 to 5.";
        if (NextLimit != null) return "The limit was changed today already.";
        if (limit == Limit) return "That is the limit already.";
        NextLimit = limit;
        return null;
    }
}
