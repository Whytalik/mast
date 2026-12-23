using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Text;

namespace MastProbe;

/// The section of Mast in a hosts file, as in Sources/MastCore/HostsFile.swift, but exact to the byte:
/// the section is only appended, so the text that was there is never rewritten.
static class HostsText
{
    public const string Begin = "# >>> mast-blocks (managed automatically, do not edit)", End = "# <<< mast-blocks";
    const string NL = "\r\n";

    public static string Section(IEnumerable<string> names)
    {
        var b = new StringBuilder(NL + Begin + NL);
        foreach (var n in names) b.Append("0.0.0.0 ").Append(n).Append(NL);
        return b.Append(End).Append(NL).ToString();
    }

    /// Where the section starts and ends, with the line break put before it; null if there is none.
    public static (int From, int To)? Find(string text)
    {
        var at = text.StartsWith(Begin, StringComparison.Ordinal) ? 0 : text.IndexOf("\n" + Begin, StringComparison.Ordinal) + 1;
        if (at == 0 && !text.StartsWith(Begin, StringComparison.Ordinal)) return null;
        var from = at;
        if (from > 0 && text[from - 1] == '\n') from--;
        if (from > 0 && text[from - 1] == '\r') from--;
        var to = Next(text, at);
        while (to < text.Length)
        {
            bool Is(string s) => string.CompareOrdinal(text, to, s, 0, s.Length) == 0;
            if (Is(End)) { to = Next(text, to); break; }
            if (!Is("0.0.0.0 ") && !Is(":: ")) break;   // the end marker is gone: whatever follows is not ours
            to = Next(text, to);
        }
        return (from, to);
    }

    static int Next(string text, int i) { var n = text.IndexOf('\n', i); return n < 0 ? text.Length : n + 1; }
    public static string Without(string text) => Find(text) is { } s ? text.Remove(s.From, s.To - s.From) : text;
}

static class HostsCheck
{
    static readonly string path = Path.Combine(Environment.SystemDirectory, @"drivers\etc\hosts");
    static string Load() => Encoding.Latin1.GetString(File.ReadAllBytes(path));   // any byte survives Latin-1

    public static void Add(IEnumerable<string> names)
    {
        var now = Load();
        if (now.StartsWith("\u00FF\u00FE") || now.StartsWith("\u00FE\u00FF")) throw new InvalidDataException("hosts is UTF-16");
        if (HostsText.Find(now) != null) throw new InvalidOperationException("a section of Mast is already there, run undo first");
        Journal.Write("hosts", "section added");
        using var f = new FileStream(path, FileMode.Open, FileAccess.Write, FileShare.Read);
        f.Seek(0, SeekOrigin.End);
        f.Write(Encoding.Latin1.GetBytes(HostsText.Section(names)));
        f.Flush(true);
    }

    public static void Remove()
    {
        for (var attempt = 0; ; attempt++)
            try
            {
                var now = Load();
                if (HostsText.Find(now) is { } s)
                {
                    using var f = new FileStream(path, FileMode.Open, FileAccess.Write, FileShare.Read);
                    f.Seek(s.From, SeekOrigin.Begin);
                    f.Write(Encoding.Latin1.GetBytes(now[s.To..]));
                    f.SetLength(f.Position);
                    f.Flush(true);
                }
                break;
            }
            catch (IOException) when (attempt < 10) { Thread.Sleep(300); }   // an antivirus may be reading it
        Native.DnsFlushResolverCache();
        Journal.Remove("hosts");
    }

    static (bool Closed, double Ms) Lookup(string name)
    {
        var t = Stopwatch.StartNew();
        try
        {
            var a = Dns.GetHostAddresses(name, AddressFamily.InterNetwork);
            return (a.Length > 0 && a.All(x => x.Equals(IPAddress.Any)), t.Elapsed.TotalMilliseconds);
        }
        catch (SocketException) { return (false, t.Elapsed.TotalMilliseconds); }
    }

    /// Seconds until Windows follows the hosts file; null if it does not.
    static double? Until(string name, bool closed, double limit)
    {
        Native.DnsFlushResolverCache();
        for (var t = Stopwatch.StartNew(); t.Elapsed.TotalSeconds < limit; Ui.Wait(0.2)) if (Lookup(name).Closed == closed) return t.Elapsed.TotalSeconds;
        return null;
    }

    static string Sec(double? s) => s is { } v ? $"after {v:0.0} s" : "NOT in time";

    static void Speed(string label)
    {
        var ms = new List<double>();
        for (var i = 0; i < 5; i++) { Native.DnsFlushResolverCache(); ms.Add(Lookup("example.net").Ms); }
        Ui.Report($"{label}: lookup of an open name, cache emptied each time: {string.Join(", ", ms.Select(x => $"{x:0}"))} ms");
    }

    static TimeSpan DnsCpu(int pid)
    {
        var h = Native.OpenProcess(Native.QueryLimited, false, pid);
        try { return h == IntPtr.Zero ? TimeSpan.Zero : Native.Cpu(h); } finally { if (h != IntPtr.Zero) Native.CloseHandle(h); }
    }

    static void Defender(DateTime since) => Ui.Report("new Defender detections: " + (Ui.PowerShell(
        $"Get-MpThreatDetection | ? {{ $_.InitialDetectionTime.ToUniversalTime() -gt [datetime]::new({since.Ticks}) }} | % {{ (Get-MpThreat -ThreatID $_.ThreatID).ThreatName }}")
        is { Length: > 0 } s ? s : "none"));

    /// True when names in the section are closed and open again afterwards.
    public static bool Small(double watch)
    {
        var since = DateTime.UtcNow;
        double? closed, open;
        bool stays;
        Watchdog.Start();
        try
        {
            Add(["example.com", "www.example.com"]);
            closed = Until("example.com", true, 15);
            Ui.Report($"example.com closed {Sec(closed)}");
            Ui.Wait(watch);
            stays = HostsText.Find(Load()) != null;
            Ui.Report($"section still there after {watch:0} s: {(stays ? "yes" : "NO, something removed it")}");
            Defender(since);
        }
        finally { Remove(); }
        open = Until("example.com", false, 15);
        Ui.Report($"open again {Sec(open)}");
        return closed != null && stays && open != null;
    }

    public const int Many = 80_000;
    /// Made-up names: the real list of adult sites has no business on somebody else's computer.
    public static bool Large(double watch)
    {
        var since = DateTime.UtcNow;
        double? closed;
        Speed("before");
        int.TryParse(Ui.PowerShell("(Get-CimInstance Win32_Service -Filter \"Name='Dnscache'\").ProcessId"), out var pid);
        Watchdog.Start();
        try
        {
            var cpu = DnsCpu(pid);
            var t = Stopwatch.StartNew();
            Add(Enumerable.Range(0, Many).Select(i => $"n{i}.mast.invalid"));
            closed = Until($"n{Many - 1}.mast.invalid", true, 60);
            Ui.Report($"{Many} entries: the last one works {Sec(closed)}");
            Speed("with the long list");
            Ui.Wait(watch);
            Ui.Report($"DNS service: {(DnsCpu(pid) - cpu).TotalSeconds:0.0} s of CPU in {t.Elapsed.TotalSeconds:0} s" + (pid == 0 ? " (service not found)" : ""));
            Ui.Report($"section still there: {(HostsText.Find(Load()) != null ? "yes" : "NO, something removed it")}");
            Defender(since);
        }
        finally { Remove(); }
        Speed("after");
        return closed != null;
    }

    public static byte[] Bytes() => File.ReadAllBytes(path);

    public static void Check(bool large)
    {
        Ui.Say(large ? $"""

            3. A long list of blocked sites
            Adds {Many} made-up names to the hosts file of Windows for about a minute, measures how fast
            sites are found, and takes them out again. The internet may be slow meanwhile.
            """ : """

            2. A blocked site
            Adds example.com to the hosts file of Windows for about a minute, looks whether it is closed
            and whether the antivirus objects, and takes it out again. If the antivirus shows a warning,
            leave it as it is and tell us; do not switch the antivirus off.
            """);
        Ui.Enter("Start?");
        Ui.Report(large ? "HOSTS, long list" : "HOSTS, one site");
        if (large) Large(20); else Small(60);
        Ui.Ask(large ? "Did the internet work normally during the check?" : "Did the antivirus show a warning?");
    }
}
