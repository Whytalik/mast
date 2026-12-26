using System.Diagnostics;
using System.Text.Json.Nodes;
using Mast.Core;

namespace Mast.App;

enum Sheet { None, Enter, Disable, DayOff, Create, Remove }

/// What the window shows, and every request to the service.
sealed class Model
{
    public MastConfig Saved = new() { SetupDone = false }, Draft = new() { SetupDone = false };
    public bool PinSet, Guarded, Down, Busy;
    public long? ResetAt, OffUntil;
    public int UnblocksLeft = 3, UnblockLimit = 3, DaysOffLeft = Pauses.DaysOffAYear;
    public int? NextLimit;
    public string? SessionPin, Error, Trouble;
    public Sheet Sheet;
    public string Tab = "Overview";
    public State State = new();

    /// Something other than the countdown is different: the window draws itself again.
    public event Action? Changed;
    public void Touch() => Changed?.Invoke();

    public bool Locked => PinSet && SessionPin == null;
    public bool Edited => !Draft.Same(Saved);

    int missed;
    public bool Heard { get; private set; }

    public async Task Refresh()
    {
        if (Busy) return;
        var s = await Link.Ask(new() { ["op"] = "state" }, seconds: 5);
        if (Busy) return;
        if (s == null) { if (++missed == 5) { Down = true; Touch(); } return; }
        missed = 0;
        Heard = true;
        Take(s);
    }

    public void Take(JsonObject s)
    {
        var pauses = (UnblocksLeft, UnblockLimit, NextLimit, DaysOffLeft);
        var was = (Saved.Encoded(), PinSet, Guarded, ResetAt, OffUntil, Down, Trouble);
        if (s["config"] is JsonObject o && MastConfig.From(o) is var c && !c.Same(Saved))
        {
            var edited = Edited;
            Saved = c;
            if (!edited) Draft = c.Copy();
        }
        (PinSet, Guarded, ResetAt, OffUntil, Down) = ((bool)s["pinSet"]!, (bool)s["guarded"]!, (long?)s["resetAt"], (long?)s["offUntil"], false);
        (UnblocksLeft, UnblockLimit, NextLimit, DaysOffLeft) = ((int?)s["unblocksLeft"] ?? 3, (int?)s["unblockLimit"] ?? 3, (int?)s["nextLimit"], (int?)s["daysOffLeft"] ?? Pauses.DaysOffAYear);
        Trouble = (string?)s["trouble"] is { Length: > 0 } t ? t : null;
        if (!PinSet) SessionPin = null;
        if (was != (Saved.Encoded(), PinSet, Guarded, ResetAt, OffUntil, Down, Trouble) || pauses != (UnblocksLeft, UnblockLimit, NextLimit, DaysOffLeft)) Touch();
    }

    async Task<bool> Run(string op, JsonObject? body = null)
    {
        body ??= [];
        body["op"] = op;
        body["pin"] ??= SessionPin ?? "";
        Busy = true; Touch();
        var a = await Link.Ask(body);
        Busy = false;
        Error = a == null ? "The Mast service did not answer. Install Mast again." : (bool)a["ok"]! ? null : (string?)a["error"];
        await Refresh();
        Touch();
        return Error == null;
    }

    public async Task<bool> Save()
    {
        var sent = Draft.Copy();
        if (!await Run("apply", new() { ["config"] = sent.Json() })) return false;
        Draft = Saved.Copy();   // the service may have cleaned something
        Touch();
        return true;
    }

    public async Task<bool> Unlock(string pin)
    {
        if (!await Run("check", new() { ["pin"] = pin })) return false;
        SessionPin = pin;
        return true;
    }

    public Task<bool> Disable(string? pin = null) => Run("disable", pin == null ? null : new() { ["pin"] = pin });

    public Task<bool> StartDayOff(string? pin = null) => Run("dayOff", pin == null ? null : new() { ["pin"] = pin });
    public Task<bool> BlockAgain() => Run("enable");
    public Task<bool> SetLimit(int n) => Run("setLimit", new() { ["value"] = n });

    public async Task<bool> SetPin(string pin)
    {
        var body = new JsonObject { ["new"] = pin };
        if (State.PinExpected) body["guarded"] = true;
        if (!await Run("setPin", body)) return false;
        State.PinExpected = false; State.Save();
        SessionPin = null;
        return true;
    }

    public Task<bool> RemovePin() => Run("removePin");
    public Task<bool> GuardPin(bool on) => Run("guardPin", new() { ["value"] = on });
    public Task<bool> Forgot() => Run("forgot");
    public Task<bool> CancelReset() => Run("cancelReset");

    /// Windows asks for an administrator, and the service program takes the PIN away.
    public async Task<bool> AdminReset()
    {
        try
        {
            using var p = Process.Start(new ProcessStartInfo(Path.Combine(AppContext.BaseDirectory, "Mast.Service.exe"), "--reset-pin") { UseShellExecute = true, Verb = "runas", WindowStyle = ProcessWindowStyle.Hidden });
            if (p != null) await p.WaitForExitAsync();
            Error = p?.ExitCode == 0 ? null : "The PIN was not reset.";
        }
        catch (System.ComponentModel.Win32Exception) { Error = "The PIN was not reset."; }   // the question was answered with no
        if (Error == null) { SessionPin = null; State.PinExpected = Guarded; State.Save(); }
        await Refresh();
        Touch();
        return Error == null;
    }

    public void WindowClosed() { SessionPin = null; Sheet = Sheet.None; Error = null; Draft = Saved.Copy(); }
}
