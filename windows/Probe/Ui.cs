using System.Diagnostics;

namespace MastProbe;

/// Talks to the person, and writes the report they send back.
static class Ui
{
    static CancellationTokenSource stop = new();
    static readonly string reportPath = Path.Combine(AppContext.BaseDirectory, "mast-probe-report.txt");
    public static string ReportPath { get; private set; } = reportPath;
    public static bool Quiet;

    public static void Begin() => Console.CancelKeyPress += (_, e) => { e.Cancel = true; stop.Cancel(); };
    public static void Reset() => stop = new();
    public static void Say(string s = "") => Console.WriteLine(s);

    /// Goes to the screen and into the report. No window titles, user names or paths here.
    public static void Report(string s)
    {
        Say("  " + s);
        if (Quiet) return;
        try { File.AppendAllText(ReportPath, s + Environment.NewLine); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            Directory.CreateDirectory(Journal.Dir);
            ReportPath = Path.Combine(Journal.Dir, "mast-probe-report.txt");
            File.AppendAllText(ReportPath, s + Environment.NewLine);
        }
    }

    /// Ctrl+C ends the wait, and with it the check; the check then cleans up.
    public static void Wait(double seconds)
    {
        if (stop.Token.WaitHandle.WaitOne(TimeSpan.FromSeconds(seconds))) throw new OperationCanceledException();
    }

    public static string Line(string prompt)
    {
        Console.Write(prompt + " ");
        var s = Console.ReadLine();
        if (s == null || stop.IsCancellationRequested) throw new OperationCanceledException();
        return s.Trim();
    }

    public static void Enter(string what) => Line(what + " [Enter, or Ctrl+C to stop]");

    public static void Ask(string question)
    {
        while (true)
        {
            var a = Line(question + " [y/n/?]").ToLowerInvariant();
            if (a is not ("y" or "n" or "?")) continue;
            Report($"{question} {(a == "y" ? "YES" : a == "n" ? "NO" : "not sure")}");
            return;
        }
    }

    /// Kind of error without its text, which may hold a path.
    public static string Short(Exception e) => $"{e.GetType().Name} 0x{e.HResult:X8}";

    public static string PowerShell(string script)
    {
        try
        {
            var i = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"))
            { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true };
            foreach (var a in new[] { "-NoProfile", "-NonInteractive", "-Command", "$ErrorActionPreference='SilentlyContinue';" + script }) i.ArgumentList.Add(a);
            using var p = Process.Start(i)!;
            var read = p.StandardOutput.ReadToEndAsync();
            if (!p.WaitForExit(30_000)) { p.Kill(); return "no answer"; }
            return string.Join(", ", read.Result.Split('\n').Select(x => x.Trim()).Where(x => x != ""));
        }
        catch (Exception e) { return Short(e); }
    }
}
