using System.Text.Json.Nodes;
using Mast.Core;

namespace Mast.Service;

/// Answers the app and keeps the hosts file and the browser rules as the settings and the clock say.
sealed class Engine(Store store, Hosts hosts, Policies policies)
{
    const long Hour = 3600, Day = 24 * Hour;
    readonly Lock gate = new();
    readonly SemaphoreSlim wake = new(0);
    readonly string[] adult = List("adult.txt"), popular = List("adult-popular.txt");
    string trouble = "";

    static string[] List(string name) =>
        [.. File.ReadAllLines(Path.Combine(AppContext.BaseDirectory, name)).Select(l => l.Trim()).Where(MastConfig.ValidHost)];

    static long Now => DateTimeOffset.UtcNow.ToUnixTimeSeconds();

    // Read once and kept here; what could not be written is tried again in the next round.
    readonly Pauses pauses = store.Pauses;
    bool unsaved;

    void Keep()
    {
        try { store.Pauses = pauses; unsaved = false; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { if (!unsaved) store.Log("off.json: " + e.Message); unsaved = true; }
    }

    Pauses Rolled()
    {
        if (pauses.Roll(DateTimeOffset.Now) || unsaved) Keep();
        return pauses;
    }

    string? Pause(Func<Pauses, string?> change)
    {
        var error = change(Rolled());
        if (error == null) Keep();
        return error;
    }

    public JsonObject Answer(JsonObject q)
    {
        lock (gate)
        {
            if (Text(q, "op") == "state") return State();
            string? error;
            try { error = Do(q); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { store.Log($"{Text(q, "op")}: {e.Message}"); error = "The settings could not be saved."; }
            wake.Release();
            return new JsonObject { ["ok"] = error == null, ["error"] = error ?? "" };
        }
    }

    static string Text(JsonObject q, string key) => q[key] is JsonValue v && v.TryGetValue<string>(out var s) ? s : "";
    static bool? Flag(JsonObject q, string key) => q[key] is JsonValue v && v.TryGetValue<bool>(out var b) ? b : null;

    JsonObject State()
    {
        var p = store.Pin;
        var off = Rolled();
        return new JsonObject
        {
            ["ok"] = true, ["config"] = store.Config.Json(), ["pinSet"] = p != null, ["guarded"] = p?.Guarded ?? false, ["phone"] = p?.Phone != null,
            ["resetAt"] = p?.ResetAt, ["offUntil"] = off.Active(DateTimeOffset.Now) ? off.Until : null, ["trouble"] = trouble,
            ["unblocksLeft"] = off.Left(), ["unblockLimit"] = off.Limit, ["nextLimit"] = off.NextLimit, ["daysOffLeft"] = off.DaysOffLeft(),
        };
    }

    /// A right code from the paired phone allows one new PIN within 5 minutes, to whoever knows that code.
    (string Code, long Until)? allowed;

    string? NewPin(Pin? was, string pin, bool? guarded)
    {
        if (!Pin.Valid(pin)) return "PIN must be 4 to 8 digits.";
        var p = Pin.Create(pin, guarded ?? was?.Guarded ?? false);
        (p.Phone, p.PhoneStep) = (was?.Phone, was?.PhoneStep ?? 0);
        store.Pin = p;
        allowed = null;
        return null;
    }

    string? Do(JsonObject q)
    {
        var p = store.Pin;
        string? Wrong() { if (p == null) return null; var e = p.Verify(Text(q, "pin"), Now); store.Pin = p; return e; }
        switch (Text(q, "op"))
        {
            case "forgot":
                if (p is { Phone: not null }) return "This PIN is reset with a code from the paired phone.";
                if (p is { Guarded: true }) return "Only an administrator can reset this PIN.";
                if (p is { ResetAt: null }) { p.ResetAt = Now + Day; store.Pin = p; }
                return null;
            case "cancelReset":
                if (p != null) { p.ResetAt = null; store.Pin = p; }
                return null;
            case "check": return Wrong();
            case "disable": return Wrong() ?? Pause(o => o.Start(DateTimeOffset.Now));
            case "dayOff": return Wrong() ?? Pause(o => o.StartDayOff(DateTimeOffset.Now));
            case "enable": return Pause(o => o.End(DateTimeOffset.Now));   // stricter, so no PIN
            case "setLimit": return Wrong() ?? Pause(o => o.Change(q["value"] is JsonValue v && v.TryGetValue<int>(out var n) ? n : -1, DateTimeOffset.Now));
            case "apply":
                if (Wrong() is { } e2) return e2;
                if (q["config"] is not JsonObject c) return "Empty settings.";
                store.Config = MastConfig.From(c).Sanitized();
                return null;
            case "setPin":
                if (Wrong() is { } e3) return e3;
                return NewPin(p, Text(q, "new"), Flag(q, "guarded"));
            case "pairPhone":
                if (p == null) return "There is no PIN yet.";
                if ((Wrong() ?? p.Pair(Text(q, "secret"), Text(q, "code"), Now)) is { } e6) return e6;
                store.Pin = p; allowed = null;
                return null;
            case "unpairPhone":
                if (Wrong() is { } e7) return e7;
                if (p != null) { (p.Phone, p.PhoneStep) = (null, 0); store.Pin = p; }
                allowed = null;
                return null;
            case "phoneCode":
                if (p == null) return "No phone is paired.";
                var e8 = p.VerifyPhone(Text(q, "code"), Now);
                store.Pin = p;
                if (e8 == null) allowed = (Text(q, "code"), Now + 300);
                return e8;
            case "phoneReset":
                if (p?.Phone == null || allowed is not { } a || a.Until <= Now || a.Code != Text(q, "code")) return "The code has expired. Ask for a new one.";
                return NewPin(p, Text(q, "new"), null);
            case "guardPin":
                if (p == null) return "There is no PIN yet.";
                if (Wrong() is { } e4) return e4;
                p.Guarded = Flag(q, "value") ?? false; p.ResetAt = null;
                store.Pin = p;
                return null;
            case "removePin":
                if (Wrong() is { } e5) return e5;
                store.Pin = null; allowed = null;
                return null;
            default: return "Unknown command.";
        }
    }

    public async Task Run(CancellationToken stop)
    {
        store.Log("started");
        while (!stop.IsCancellationRequested)
        {
            Cycle();
            try { await wake.WaitAsync(TimeSpan.FromSeconds(5), stop); } catch (OperationCanceledException) { }
            while (wake.Wait(0)) { }
        }
        store.Log("stopped");
    }

    void Cycle()
    {
        MastConfig c;
        bool off;
        lock (gate)
        {
            TimeZoneInfo.ClearCachedData();
            if (store.Pin is { ResetAt: { } t } && Now >= t) store.Pin = null;
            (c, off) = (store.Config, Rolled().Active(DateTimeOffset.Now));
        }
        var closes = c.SetupDone && !off;
        var problems = new List<string>();
        void Try(string what, Action a) { try { a(); } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException) { problems.Add($"{what}: {e.Message}"); } }
        // The DNS service may hold the hosts file for a moment; the next round tries again.
        Try("hosts", () => { if (hosts.Apply(closes ? c.BlockedDomains(DateTimeOffset.Now) : [], closes && c.Adult ? adult : [])) store.Log("hosts written"); });
        Try("browser rules", () => { if (closes) policies.Apply(c.AlwaysBlockedSites(), c.Adult ? popular : []); else policies.Remove(); });
        var all = string.Join("; ", problems);
        if (all != trouble) { trouble = all; store.Log(all == "" ? "works again" : all); }
    }

    public bool Remove()
    {
        for (var i = 0; ; i++)
            try { hosts.Apply([], []); policies.Remove(); return true; }
            catch (IOException) when (i < 100) { Thread.Sleep(300); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidDataException) { store.Log("remove: " + e.Message); return false; }
    }
}
