using System.Diagnostics;

namespace MastProbe;

record App(string Name, string Path, int Session);

/// Hides an app, stops all its processes, wakes them and shows the same windows again.
static class Sleeper
{
    /// Never touched: Windows itself, and the terminals the probe may run in.
    static readonly HashSet<string> Protected = new(StringComparer.OrdinalIgnoreCase)
    {
        "system", "registry", "smss.exe", "csrss.exe", "wininit.exe", "winlogon.exe", "services.exe", "lsass.exe", "svchost.exe", "dwm.exe",
        "explorer.exe", "sihost.exe", "taskhostw.exe", "ctfmon.exe", "fontdrvhost.exe", "runtimebroker.exe", "applicationframehost.exe",
        "startmenuexperiencehost.exe", "shellexperiencehost.exe", "shellhost.exe", "searchhost.exe", "searchapp.exe", "textinputhost.exe",
        "lockapp.exe", "logonui.exe", "systemsettings.exe", "taskmgr.exe", "audiodg.exe", "msmpeng.exe", "securityhealthsystray.exe",
        "conhost.exe", "openconsole.exe", "windowsterminal.exe", "cmd.exe", "powershell.exe", "pwsh.exe", "mast-probe.exe",
    };
    const string WebView = "msedgewebview2.exe";

    static bool Allowed(int pid, string path) =>
        pid > 4 && pid != Environment.ProcessId && !Protected.Contains(Path.GetFileName(path)) && !Same(path, Environment.ProcessPath);
    static bool Same(string? a, string? b) => string.Equals(a, b, StringComparison.OrdinalIgnoreCase);

    /// The process a window belongs to, looking inside the frame of a Store app.
    static int AppOf(IntPtr w)
    {
        var pid = Native.Owner(w);
        return Same(Path.GetFileName(Native.Look(pid)?.Path), "applicationframehost.exe") ? Native.InnerOwner(w) : pid;
    }

    public static List<App> Open()
    {
        var apps = new List<App>();
        foreach (var w in Native.VisibleWindows())
        {
            if (!Native.Titled(w) || Native.Cloaked(w)) continue;
            var pid = AppOf(w);
            if (Native.Look(pid) is not { } p || !Allowed(pid, p.Path) || apps.Any(a => Same(a.Path, p.Path))) continue;
            apps.Add(new App(Path.GetFileName(p.Path), p.Path, Native.Session(pid)));
        }
        return apps.OrderBy(a => a.Name, StringComparer.OrdinalIgnoreCase).ToList();
    }

    /// Every process with the same program file, and helpers they started from the same folder or as a web view.
    /// Other apps opened from it (a link clicked in a chat starts the browser) are not part of it.
    public static List<Proc> Members(App app)
    {
        var all = new Dictionary<int, (int Parent, long Start, string Path)>();
        foreach (var (pid, parent, _) in Native.Processes())
            if (Native.Session(pid) == app.Session && Native.Look(pid) is { } p && Allowed(pid, p.Path)) all[pid] = (parent, p.Start, p.Path);
        var mine = all.Where(x => Same(x.Value.Path, app.Path)).Select(x => x.Key).ToHashSet();
        var folder = Path.GetDirectoryName(app.Path) + "\\";
        for (var grew = true; grew;)
        {
            grew = false;
            foreach (var (pid, p) in all)
                if (!mine.Contains(pid) && mine.Contains(p.Parent) && all[p.Parent].Start <= p.Start
                    && (p.Path.StartsWith(folder, StringComparison.OrdinalIgnoreCase) || Same(Path.GetFileName(p.Path), WebView)))
                    grew |= mine.Add(pid);
        }
        return mine.Select(pid => new Proc(pid, all[pid].Start)).ToList();
    }

    public record Result(int Processes, int Windows, TimeSpan CpuAsleep, double WorstShellMs, double? AnswerMs);

    /// Hide, wait, stop, sleep, wake. Whatever happens in between, the app is woken: here, or by the watchdog.
    public static Result Run(App app, double hide, double sleep, int deadline = Watchdog.Limit, Action? asleep = null)
    {
        if (hide + sleep > Watchdog.Limit) throw new ArgumentException("too long");
        var handles = new Dictionary<Proc, IntPtr>();
        var members = Members(app);
        try
        {
            foreach (var p in members) handles[p] = Grab(p);   // refused rights show here, before anything has changed
            Watchdog.Start(deadline);
            var pids = members.Select(p => p.Pid).ToHashSet();
            var windows = Native.VisibleWindows().Where(w => pids.Contains(AppOf(w))).Select(w => new Win(w, Native.Owner(w))).ToList();
            var entry = new SleepEntry(Guid.NewGuid().ToString("N"), [], windows);
            Journal.Write("sleep", entry);
            foreach (var w in windows) Native.ShowWindowAsync((IntPtr)w.Handle, 0);
            Ui.Wait(hide);

            // an app may start a helper while it is being stopped, so look again until there is nothing new
            for (var pass = 0; pass < 3; pass++)
            {
                var fresh = Members(app).Where(p => !entry.Procs.Contains(p)).ToList();
                if (fresh.Count == 0) break;
                foreach (var p in fresh) if (!handles.ContainsKey(p)) handles[p] = Grab(p);
                entry = entry with { Procs = [.. entry.Procs, .. fresh] };
                Journal.Write("sleep", entry);
                foreach (var p in fresh)
                    if (Native.NtSuspendProcess(handles[p]) is var s && s < 0) throw new InvalidOperationException($"a process could not be stopped (0x{s:X8})");
            }

            TimeSpan Used() => entry.Procs.Aggregate(TimeSpan.Zero, (t, p) => t + Native.Cpu(handles[p]));
            var before = Used();
            asleep?.Invoke();
            double worst = 0;
            for (var c = Stopwatch.StartNew(); c.Elapsed.TotalSeconds < sleep;)
            {
                var shell = Native.GetShellWindow();
                if (shell != IntPtr.Zero) { var t = Stopwatch.StartNew(); Native.Answers(shell, 2000); worst = Math.Max(worst, t.Elapsed.TotalMilliseconds); }
                Ui.Wait(Math.Min(1, Math.Max(0.05, sleep - c.Elapsed.TotalSeconds)));
            }
            var used = Used() - before;
            WakePending();
            double? answer = null;
            if (windows.Count > 0) { var t = Stopwatch.StartNew(); if (Native.Answers((IntPtr)windows[0].Handle, 15_000)) answer = t.Elapsed.TotalMilliseconds; }
            return new Result(entry.Procs.Count, windows.Count, used, worst, answer);
        }
        finally
        {
            WakePending();
            foreach (var h in handles.Values) Native.CloseHandle(h);
        }
    }

    /// The open handle also keeps Windows from giving the number to another process.
    static IntPtr Grab(Proc p)
    {
        var h = Native.OpenProcess(Native.SuspendResume | Native.QueryLimited | Native.Synchronize, false, p.Pid);
        if (h == IntPtr.Zero) throw new UnauthorizedAccessException("this app runs with higher rights than the probe");
        if (Native.GetProcessTimes(h, out var start, out _, out _, out _) && start == p.Start) return h;
        Native.CloseHandle(h);
        throw new InvalidOperationException("a process has just ended, try again");
    }

    public static void WakePending()
    {
        if (Journal.Claim<SleepEntry>("sleep") is not { } e) return;
        foreach (var p in e.Procs)
        {
            var h = Native.OpenProcess(Native.SuspendResume | Native.QueryLimited, false, p.Pid);
            if (h == IntPtr.Zero) continue;
            if (Native.GetProcessTimes(h, out var start, out _, out _, out _) && start == p.Start) Native.NtResumeProcess(h);
            Native.CloseHandle(h);
        }
        foreach (var w in e.Windows)
            if (Native.IsWindow((IntPtr)w.Handle) && Native.Owner((IntPtr)w.Handle) == w.Pid) Native.ShowWindowAsync((IntPtr)w.Handle, 8);   // shown, but not brought to the front
    }

    public static void Check()
    {
        Ui.Say("""

            1. An app falls asleep
            The app you choose disappears for about 30 seconds and then comes back as it was.
            Save your work in it first. For a good test, type a few words and leave them unsaved,
            in a NEW document or message that you would not miss.
            """);
        var apps = Open();
        if (apps.Count == 0) { Ui.Say("No open app found."); return; }
        for (var i = 0; i < apps.Count; i++) Ui.Say($"  {i + 1}. {apps[i].Name}");
        if (!int.TryParse(Ui.Line("Number of the app:"), out var n) || n < 1 || n > apps.Count) return;
        var app = apps[n - 1];
        Ui.Enter($"{app.Name} will sleep for 30 seconds.");
        Ui.Report($"SLEEP {app.Name}");
        var r = Run(app, 3, 30, asleep: () => Ui.Say("""
              Asleep. Meanwhile use the computer: open the Start menu and File Explorer, copy and paste some text,
              switch between windows. Notice whether anything gets stuck.
            """));
        Ui.Report($"processes {r.Processes}, windows {r.Windows}, CPU used while asleep {r.CpuAsleep.TotalMilliseconds:0} ms");
        Ui.Report($"desktop answered within {r.WorstShellMs:0} ms, app answered {(r.AnswerMs is { } ms ? $"{ms:0} ms after waking" : "NOT within 15 s")}");
        Ui.Ask("Did all windows of the app come back?");
        Ui.Ask("Is the unsaved text still there?");
        Ui.Ask("Does the app work normally (type, click, load something new)?");
        Ui.Ask("Did the rest of the computer work normally meanwhile?");
    }
}
