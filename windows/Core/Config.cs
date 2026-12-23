using System.Globalization;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Mast.Core;

/// The settings model (blocks.json), as in Sources/MastCore/Config.swift, without apps and night time, which
/// Windows does not have yet. Reading is forgiving: a missing or broken field gets its default.
public sealed class SiteGroup
{
    public string Name = "";
    public string? Icon;
    public List<string> Domains = [], Allow = [];
    public bool Enabled = true;
    public List<int> Days = [.. Schedule.AllDays];

    public bool Blocked(DateTimeOffset at, IReadOnlyList<string> free) =>
        Enabled && Days.Contains(Schedule.Weekday(at))
        && !Allow.SelectMany(a => a == "free" ? free : [a]).Any(r => Schedule.InRange(r, at));
}

public sealed class MastConfig
{
    static readonly string[] CommonSubdomains = ["www", "m", "mobile", "old", "new", "web", "app"];

    public bool SetupDone = true, Adult;
    public int Work = 50, Rest = 10;
    public List<int> BreakDays = [.. Schedule.AllDays];
    public List<string> Free = ["19:00-21:00"], AdultSites = [];
    public List<SiteGroup> Groups = [];

    public static bool ValidHost(string s) => s.Length is > 0 and < 254 && s.All(c => char.IsAsciiLetterOrDigit(c) || c is '.' or '-');

    public static MastConfig? Read(string? json)
    {
        try { return json != null && JsonNode.Parse(json) is JsonObject o ? From(o) : null; }
        catch (Exception e) when (e is JsonException or ArgumentException) { return null; }   // ArgumentException: a key twice
    }

    public static MastConfig From(JsonObject o) => new()
    {
        SetupDone = One(o, "setupDone", true), Adult = One(o, "adult", true),
        Work = One(o, "work", 50), Rest = One(o, "rest", 10),
        BreakDays = Many<int>(o, "breakDays") ?? [.. Schedule.AllDays],
        Free = Many<string>(o, "free") ?? ["19:00-21:00"], AdultSites = Many<string>(o, "adultSites") ?? [],
        Groups = (o["groups"] as JsonArray ?? []).OfType<JsonObject>().Select(g => new SiteGroup
        {
            Name = One(g, "name", ""), Icon = g["icon"] is JsonValue v && v.TryGetValue<string>(out var i) ? i : null,
            Domains = Many<string>(g, "domains") ?? [], Allow = Many<string>(g, "allow") ?? [],
            Enabled = One(g, "enabled", true), Days = Many<int>(g, "days") ?? [.. Schedule.AllDays],
        }).ToList(),
    };

    static T One<T>(JsonObject o, string key, T other) => o[key] is JsonValue v && v.TryGetValue<T>(out var x) ? x : other;

    static List<T>? Many<T>(JsonObject o, string key)
    {
        if (o[key] is not JsonArray a) return null;
        var all = new List<T>();
        foreach (var n in a) if (n is JsonValue v && v.TryGetValue<T>(out var x)) all.Add(x); else return null;
        return all;
    }

    public JsonObject Json()
    {
        static JsonArray List<T>(IEnumerable<T> l) => new([.. l.Select(x => (JsonNode?)JsonValue.Create(x))]);
        return new JsonObject
        {
            ["setupDone"] = SetupDone, ["work"] = Work, ["rest"] = Rest, ["breakDays"] = List(BreakDays), ["free"] = List(Free),
            ["adult"] = Adult, ["adultSites"] = List(AdultSites),
            ["groups"] = new JsonArray([.. Groups.Select(g =>
            {
                var o = new JsonObject { ["name"] = g.Name, ["domains"] = List(g.Domains), ["allow"] = List(g.Allow), ["enabled"] = g.Enabled, ["days"] = List(g.Days) };
                if (g.Icon != null) o["icon"] = g.Icon;
                return (JsonNode)o;
            })]),
        };
    }

    static readonly JsonSerializerOptions pretty = new() { WriteIndented = true, Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };
    public string Encoded() => Json().ToJsonString(pretty);
    public MastConfig Copy() => From(Json());
    public bool Same(MastConfig other) => Encoded() == other.Encoded();

    /// Only what the service may store. Everything the app sends goes through here.
    public MastConfig Sanitized()
    {
        static List<int> Days(List<int> d) => [.. d.Intersect(Schedule.AllDays).Order()];
        static List<string> Hosts(List<string> h) => [.. h.Select(x => x.ToLowerInvariant().Trim()).Where(ValidHost).Distinct()];
        var c = Copy();
        c.Work = Math.Clamp(Work, 10, 180);
        c.Rest = Math.Clamp(Rest, 1, 60);
        c.BreakDays = Days(BreakDays);
        c.Free = [.. Free.Where(r => Schedule.Range(r) != null)];
        c.AdultSites = Hosts(AdultSites);
        foreach (var g in c.Groups)
        {
            if (g.Name.Length > 60) g.Name = g.Name[..60];
            if (g.Icon is { } i && (i.Length is 0 or > 40 || !i.All(x => char.IsAsciiLetterLower(x) || char.IsAsciiDigit(x) || x == '.'))) g.Icon = null;
            g.Domains = Hosts(g.Domains);
            g.Allow = [.. g.Allow.Where(r => r == "free" || Schedule.Range(r) != null)];
            g.Days = Days(g.Days);
        }
        return c;
    }

    public List<string> BlockedDomains(DateTimeOffset at) => !SetupDone ? [] :
        [.. Groups.Where(g => g.Blocked(at, Free)).SelectMany(g => g.Domains).Concat(Adult ? AdultSites : [])
            .SelectMany(h => h.StartsWith("www.", StringComparison.Ordinal) ? [h] : CommonSubdomains.Select(s => s + "." + h).Prepend(h))
            .Where(ValidHost).Distinct().Order(StringComparer.Ordinal)];

    /// Sites closed at all hours, for browser policies: those cover subdomains by themselves, but browsers read them
    /// again only every 15 minutes or so, too late for a group that opens.
    public List<string> AlwaysBlockedSites() => !SetupDone ? [] :
        [.. Groups.Where(g => g.Enabled && g.Allow.Count == 0 && Schedule.AllDays.All(g.Days.Contains)).SelectMany(g => g.Domains)
            .Concat(Adult ? AdultSites : []).Where(ValidHost)
            .Select(h => h.StartsWith("www.", StringComparison.Ordinal) ? h[4..] : h).Distinct().Order(StringComparer.Ordinal)];

    public bool IsFree(DateTimeOffset at) => Free.Any(r => Schedule.InRange(r, at));
    public bool BreaksRun(DateTimeOffset at) => SetupDone && BreakDays.Contains(Schedule.Weekday(at)) && !IsFree(at);

    /// Site names out of what a person typed or pasted: addresses, lists, any separators.
    public static List<string> HostsFrom(string text)
    {
        var found = new List<string>();
        foreach (var part in text.ToLowerInvariant().Split([' ', ',', ';', '\n', '\r', '\t'], StringSplitOptions.RemoveEmptyEntries))
        {
            var h = part.Contains("://") ? part[(part.IndexOf("://", StringComparison.Ordinal) + 3)..] : part;
            h = h.Split('/', '?', '#')[0].Split('@')[^1].Split(':')[0].Trim('.');
            if (h.StartsWith("www.", StringComparison.Ordinal)) h = h[4..];
            if (!h.All(char.IsAscii)) try { h = new IdnMapping().GetAscii(h); } catch (ArgumentException) { continue; }
            if (h.Contains('.') && ValidHost(h) && !found.Contains(h)) found.Add(h);
        }
        return found;
    }
}
