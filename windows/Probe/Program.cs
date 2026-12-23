using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32;
using MastProbe;

// The commands after "undo" are for the probe itself and for the self-test.
switch (args)
{
    case []: return Menu();
    case ["undo"]: Ui.Say(Undo.All() ? "Everything is as it was." : "Not everything could be put back."); return Journal.Pending ? 1 : 0;
    case ["watchdog", var pid, var id, var deadline]: return Watchdog.Run(int.Parse(pid), id, int.Parse(deadline));
    case ["selftest", .. var parts]: return SelfTest.Run(parts);
    case ["selftest-sleep", var pid, var seconds, var deadline]: return SelfTest.Sleep(int.Parse(pid), double.Parse(seconds), int.Parse(deadline));
    case ["selftest-app", var map]: return SelfTest.StandIn(map);
    default: Ui.Say("mast-probe         the checks\nmast-probe undo    put back whatever a check has changed"); return 2;
}

static int Menu()
{
    Ui.Begin();
    var admin = Environment.IsPrivilegedProcess;
    Ui.Say("""
        Mast probe: can Mast work on Windows?
        Each check says what it is going to do, waits for your Enter and puts everything back.
        Nothing is sent anywhere. The answers go into mast-probe-report.txt, which you can read before you send it.
        """);
    if (Journal.Pending) { Ui.Say("\nAn earlier check was cut short. Putting things back:"); Undo.All(); }
    using (var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Windows NT\CurrentVersion"))
        Ui.Report($"--- {DateTime.Now:yyyy-MM-dd HH:mm}, Windows build {Environment.OSVersion.Version.Build}.{k?.GetValue("UBR")} {k?.GetValue("DisplayVersion")} {k?.GetValue("EditionID")}, "
            + $"{RuntimeInformation.OSArchitecture}, {(admin ? "administrator" : "normal user")}");
    Ui.Report("antivirus: " + Ui.PowerShell("Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct | % displayName"));

    while (true)
    {
        Ui.Reset();
        Ui.Say($"""

            1  An app falls asleep and wakes (try a browser, a chat, and Word or Notepad)
            2  A blocked site{(admin ? "" : "              (needs administrator)")}
            3  A long list of blocked sites{(admin ? "" : "(needs administrator)")}
            4  Rules for browsers{(admin ? "" : "          (needs administrator)")}
            5  A call
            0  Finish
            """);
        try
        {
            var c = Ui.Line("Number:");
            if (c == "0") break;
            if (c is "2" or "3" or "4" && !admin)
            {
                Ui.Enter("This opens a second window with administrator rights.");
                Process.Start(new ProcessStartInfo(Environment.ProcessPath!) { UseShellExecute = true, Verb = "runas" })?.Dispose();
                return 0;
            }
            switch (c)
            {
                case "1": Sleeper.Check(); break;
                case "2": HostsCheck.Check(false); break;
                case "3": HostsCheck.Check(true); break;
                case "4": Policies.Check(); break;
                case "5": Calls.Check(); break;
            }
        }
        catch (OperationCanceledException) { Ui.Report("stopped by the user"); if (Console.IsInputRedirected) break; }
        catch (Exception e) { Ui.Report("failed: " + Ui.Short(e)); Ui.Say("  " + e.Message); }
        if (Journal.Pending) Undo.All();
    }
    Ui.Say($"\nDone. The report: {Ui.ReportPath}\nPress Enter to close.");
    Console.ReadLine();   // a window opened by a double click would vanish with the path
    return Journal.Pending ? 1 : 0;
}
