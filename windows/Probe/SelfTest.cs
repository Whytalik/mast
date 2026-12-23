using System.Diagnostics;
using System.IO.MemoryMappedFiles;
using System.Text;
using Microsoft.Win32;

namespace MastProbe;

/// Runs on GitHub, never on the computer of a tester: `hosts` and `policies` change the real system for a moment.
static class SelfTest
{
    static int failed;
    static void Expect(bool ok, string what) { Console.WriteLine((ok ? "ok    " : "FAIL  ") + what); if (!ok) failed++; }

    public static int Run(string[] parts)
    {
        Ui.Quiet = true;
        foreach (var p in parts)
            switch (p)
            {
                case "text": Text(); break;
                case "sleep": SleepAll(); break;
                case "hosts": Hosts(); break;
                case "policies": Rules(); break;
                case "calls": Look(); break;
                default: Expect(false, "unknown part " + p); break;
            }
        Expect(!Journal.Pending, "nothing is left to undo");
        return failed == 0 ? 0 : 1;
    }

    // Needs no Windows.
    static void Text()
    {
        var section = HostsText.Section(["example.com", "example.net"]);
        foreach (var (name, text) in new[] {
            ("CRLF", "127.0.0.1 localhost\r\n"), ("LF", "127.0.0.1 localhost\n"), ("no line break at the end", "# a\r\n127.0.0.1 x"),
            ("blank lines at the end", "a\r\n\r\n\r\n"), ("empty", ""), ("other bytes", Encoding.Latin1.GetString([0xEF, 0xBB, 0xBF, 0xC0, 0x80, 0xFF, 13, 10])) })
        {
            Expect(HostsText.Without(text + section) == text, $"hosts, {name}: the same afterwards");
            Expect(HostsText.Without(text) == text, $"hosts, {name}: untouched without a section");
            Expect(HostsText.Without(text + section + "10.0.0.1 later\r\n") == text + "10.0.0.1 later\r\n", $"hosts, {name}: a line added after the section stays");
            var torn = section[..section.IndexOf(HostsText.End, StringComparison.Ordinal)];
            Expect(HostsText.Without(text + torn + "10.0.0.1 later\r\n") == text + "10.0.0.1 later\r\n", $"hosts, {name}: end marker gone, a foreign line stays");
        }
    }

    // MARK: sleep

    /// An app with a window that counts. Memory is shared, so that reading it never waits for the sleeping app.
    public static int StandIn(string map)
    {
        using var m = MemoryMappedFile.OpenExisting(map);
        using var v = m.CreateViewAccessor();
        var w = Native.CreateWindowExW(0, "STATIC", "Mast stand-in", 0x10CF0000, 50, 50, 300, 200, 0, 0, 0, 0);
        v.Write(8, w.ToInt64());
        for (long i = 1; ; i++)
        {
            while (Native.PeekMessageW(out var msg, 0, 0, 0, 1)) Native.DispatchMessageW(ref msg);
            v.Write(0, i);
            Thread.Sleep(20);
        }
    }

    public static int Sleep(int pid, double seconds, int deadline)
    {
        Ui.Quiet = true;
        Sleeper.Run(AppWith(pid), 1, seconds, deadline);
        return 0;
    }

    static App AppWith(int pid) { var p = Native.Look(pid)!.Value.Path; return new App(Path.GetFileName(p), p, Native.Session(pid)); }

    static void SleepAll()
    {
        // a copy under another name, because the probe never touches its own program file
        var dir = Directory.CreateTempSubdirectory("mast-stand-in");
        var exe = Path.Combine(dir.FullName, "mast-stand-in.exe");
        File.Copy(Environment.ProcessPath!, exe);
        var map = "Local\\mast-" + Guid.NewGuid().ToString("N");
        using var m = MemoryMappedFile.CreateNew(map, 16);
        using var v = m.CreateViewAccessor();
        using var app = Process.Start(new ProcessStartInfo(exe, ["selftest-app", map]) { UseShellExecute = false })!;
        try
        {
            long Count() => v.ReadInt64(0);
            bool Shown() => Native.IsWindowVisible((IntPtr)v.ReadInt64(8));
            bool Moves() { var a = Count(); Thread.Sleep(700); return Count() > a; }
            bool Soon(Func<bool> f, double s) { for (var t = Stopwatch.StartNew(); t.Elapsed.TotalSeconds < s; Thread.Sleep(100)) if (f()) return true; return false; }

            Expect(Soon(() => Count() > 0 && Shown(), 20) && Moves(), "the stand-in runs and shows a window");
            bool still = false, hidden = false;
            var r = Sleeper.Run(AppWith(app.Id), 1, 3, asleep: () => { still = !Moves(); hidden = !Shown(); });
            Expect(still && hidden, "asleep: it does not count, its window is hidden");
            Expect(r.CpuAsleep == TimeSpan.Zero, $"asleep: no CPU used ({r.CpuAsleep.TotalMilliseconds} ms)");
            Expect(Moves() && Soon(Shown, 5), "awake: it counts and shows its window");
            Expect(r is { Processes: 1, Windows: >= 1, AnswerMs: not null }, $"result: {r}");

            Process Other(string seconds, string deadline) =>
                Process.Start(new ProcessStartInfo(Environment.ProcessPath!, ["selftest-sleep", app.Id.ToString(), seconds, deadline]) { UseShellExecute = false })!;
            using (var p = Other("40", "60"))
            {
                Expect(Soon(() => !Moves(), 20), "asleep by another probe");
                p.Kill();
                Expect(Soon(Moves, 10) && Soon(Shown, 5), "that probe is killed: the watchdog wakes the app");
                Expect(Soon(() => !Journal.Pending, 5), "the watchdog leaves nothing behind");
            }
            using (var p = Other("40", "6"))
            {
                Expect(Soon(() => !Moves(), 20), "asleep again");
                Expect(Soon(Moves, 12) && !p.HasExited, "time is up while the probe still runs: the watchdog wakes the app");
                p.Kill();
            }
            Expect(Moves(), "still awake at the end");
        }
        finally { app.Kill(); app.WaitForExit(); }
    }

    // MARK: the real system

    static void Hosts()
    {
        var before = HostsCheck.Bytes();
        Expect(HostsCheck.Small(5), "hosts: a site closes and opens again");
        Expect(before.SequenceEqual(HostsCheck.Bytes()), "hosts: the same bytes afterwards");
        HostsCheck.Add(["example.com"]);
        using (var p = Process.Start(new ProcessStartInfo(Environment.ProcessPath!, ["undo"]) { UseShellExecute = false })!) p.WaitForExit();
        Expect(before.SequenceEqual(HostsCheck.Bytes()) && !Journal.Pending, "hosts: undo after a crash, the same bytes");
        Expect(HostsCheck.Large(5), "hosts: the long list works");
        Expect(before.SequenceEqual(HostsCheck.Bytes()), "hosts: the same bytes after the long list");
    }

    static string Dump(string path)
    {
        using var k = Registry.LocalMachine.OpenSubKey(path);
        return k == null ? "" : $"[{path}]" + string.Concat(k.GetValueNames().Order().Select(n => $"{n}={k.GetValue(n)};")) + string.Concat(k.GetSubKeyNames().Order().Select(n => Dump(path + "\\" + n)));
    }

    static void Rules()
    {
        const string root = @"SOFTWARE\Policies";
        var before = Dump(root);
        var use = Policies.Add(false);
        Expect(use.Count > 0 && Dump(root).Contains("1=example.org"), "rules: written for " + string.Join(", ", use));
        Expect(Policies.Add(false).Count == 0, "rules: existing ones are left alone");
        Policies.Remove();
        Expect(Dump(root) == before, "rules: the registry is as before");
    }

    static void Look()
    {
        Calls.InUse("microphone"); Calls.InUse("webcam");
        try { Expect(true, $"calls: {Calls.Streams(true).Count} microphone and {Calls.Streams(false).Count} sound streams"); }
        catch (Exception e) { Expect(false, "calls: " + e); }
    }
}
