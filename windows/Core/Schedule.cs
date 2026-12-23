using System.Text.RegularExpressions;

namespace Mast.Core;

/// The same rules as Sources/MastCore/Schedule.swift. Dates carry their own wall clock, so tests need no time zone.
public static partial class Schedule
{
    public static readonly int[] AllDays = [1, 2, 3, 4, 5, 6, 7];   // Monday is 1

    [GeneratedRegex(@"^[0-9]{1,2}:[0-9]{2}\z")] private static partial Regex Time();

    public static int Weekday(DateTimeOffset d) => ((int)d.DayOfWeek + 6) % 7 + 1;

    public static int? Minutes(string s)
    {
        s = s.Trim();
        if (!Time().IsMatch(s)) return null;
        var p = s.Split(':');
        int h = int.Parse(p[0]), m = int.Parse(p[1]);
        return h < 24 && m < 60 ? h * 60 + m : null;
    }

    public static (int From, int To)? Range(string s)
    {
        var p = s.Split('-');
        return p.Length == 2 && Minutes(p[0]) is { } a && Minutes(p[1]) is { } b ? (a, b) : null;
    }

    /// The end is not included; a range may cross midnight.
    public static bool InRange(string spec, DateTimeOffset d)
    {
        if (Range(spec) is not var (a, b)) return false;
        var now = d.Hour * 60 + d.Minute;
        return a <= b ? now >= a && now < b : now >= a || now < b;
    }

    public static string Text(int minutes) => $"{minutes / 60 % 24:00}:{minutes % 60:00}";
}
