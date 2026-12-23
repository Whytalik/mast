using System.Diagnostics;

namespace MastProbe;

/// A second process that cleans up if the first one is closed or crashes, and wakes an app after a minute at the latest.
static class Watchdog
{
    public const int Limit = 60;

    /// Returns once the watchdog is on guard. Nothing may be changed before that.
    public static void Start(int deadline = 0)
    {
        var id = "Local\\MastProbe-" + Guid.NewGuid().ToString("N");
        using var ready = new EventWaitHandle(false, EventResetMode.ManualReset, id);
        // its own hidden console: closing our window must not close it too
        var i = new ProcessStartInfo(Environment.ProcessPath!) { UseShellExecute = false, CreateNoWindow = true };
        foreach (var a in new[] { "watchdog", Environment.ProcessId.ToString(), id, deadline.ToString() }) i.ArgumentList.Add(a);
        using var p = Process.Start(i)!;
        if (!ready.WaitOne(20_000)) { p.Kill(); throw new InvalidOperationException("the watchdog did not start"); }
    }

    public static int Run(int parent, string id, int deadline)
    {
        Process? p = null;
        try { p = Process.GetProcessById(parent); _ = p.SafeHandle; } catch (Exception e) when (e is ArgumentException or InvalidOperationException) { }
        using (var ready = EventWaitHandle.OpenExisting(id)) ready.Set();
        if (p != null && deadline > 0 && !p.WaitForExit(deadline * 1000)) Sleeper.WakePending();
        p?.WaitForExit();
        Undo.All();
        return 0;
    }
}

static class Undo
{
    /// True when nothing is left to undo.
    public static bool All()
    {
        Try("sleep", () => Sleeper.WakePending());
        Try("hosts", HostsCheck.Remove);
        Try("policies", Policies.Remove);
        return !Journal.Pending;
    }

    static void Try(string name, Action a)
    {
        if (!Journal.Has(name)) return;
        try { a(); Ui.Say($"{name}: put back"); }
        catch (Exception e) { Ui.Say($"{name}: could not be put back ({Ui.Short(e)}). Run mast-probe undo as administrator."); }
    }
}
