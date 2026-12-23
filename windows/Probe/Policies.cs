using Microsoft.Win32;

namespace MastProbe;

/// A blocked site and "Secure DNS" off, as rules for Chrome and Edge. Rules that are already there are left alone.
static class Policies
{
    const string Site = "example.org";
    static readonly Dictionary<string, (string Key, string Exe, string Page)> Browsers = new()
    {
        ["Chrome"] = (@"SOFTWARE\Policies\Google\Chrome", "chrome.exe", "chrome://policy"),
        ["Edge"] = (@"SOFTWARE\Policies\Microsoft\Edge", "msedge.exe", "edge://policy"),
    };

    static bool Installed(string exe)
    {
        foreach (var root in new[] { Registry.LocalMachine, Registry.CurrentUser })
            using (var k = root.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\" + exe)) if (k != null) return true;
        return false;
    }

    static bool Taken(string key)
    {
        using var k = Registry.LocalMachine.OpenSubKey(key);
        using var list = k?.OpenSubKey("URLBlocklist");
        return k?.GetValue("DnsOverHttpsMode") != null || list != null;
    }

    static IEnumerable<string> Chain(string key) => [key + @"\URLBlocklist", key, key[..key.LastIndexOf('\\')]];
    static bool Exists(string key) { using var k = Registry.LocalMachine.OpenSubKey(key); return k != null; }

    /// The browsers that got the rules.
    public static List<string> Add(bool installedOnly)
    {
        var use = new List<string>();
        foreach (var (name, b) in Browsers)
            if (installedOnly && !Installed(b.Exe)) Ui.Report($"{name}: not installed");
            else if (Taken(b.Key)) Ui.Report($"{name}: has such rules already, skipped");
            else use.Add(name);
        if (use.Count == 0) return use;
        Journal.Write("policies", new PolicyEntry(use, use.SelectMany(n => Chain(Browsers[n].Key)).Where(k => !Exists(k)).ToList()));
        foreach (var n in use)
        {
            using var k = Registry.LocalMachine.CreateSubKey(Browsers[n].Key);
            k.SetValue("DnsOverHttpsMode", "off");
            using var list = k.CreateSubKey("URLBlocklist");
            list.SetValue("1", Site);
        }
        return use;
    }

    /// Takes out only the values the probe writes, and only keys that were not there before and are empty now.
    public static void Remove()
    {
        if (Journal.Read<PolicyEntry>("policies") is not { } e) { Journal.Remove("policies"); return; }
        foreach (var n in e.Browsers.Where(Browsers.ContainsKey))
        {
            var key = Browsers[n].Key;
            using (var k = Registry.LocalMachine.OpenSubKey(key, true)) if (k?.GetValue("DnsOverHttpsMode") as string == "off") k.DeleteValue("DnsOverHttpsMode");
            using (var k = Registry.LocalMachine.OpenSubKey(key + @"\URLBlocklist", true)) if (k?.GetValue("1") as string == Site) k.DeleteValue("1");
            foreach (var c in Chain(key).Where(e.Created.Contains))
            {
                bool empty;
                using (var k = Registry.LocalMachine.OpenSubKey(c)) empty = k is { SubKeyCount: 0, ValueCount: 0 };
                if (empty) Registry.LocalMachine.DeleteSubKey(c, false);
            }
        }
        Journal.Remove("policies");
    }

    public static void Check()
    {
        Ui.Say($"""

            4. Rules for browsers
            Tells Chrome and Edge to block {Site} and to use the DNS of Windows, until you have answered
            the questions. The browser says "managed by your organization" meanwhile.
            """);
        Ui.Enter("Start?");
        Ui.Report("BROWSER RULES");
        Watchdog.Start();
        List<string> use;
        try
        {
            use = Add(true);
            foreach (var n in use)
            {
                Ui.Say($"  Open {n}. If {Site} opens, go to {Browsers[n].Page}, press \"Reload policies\", and try again.");
                Ui.Ask($"{n}: is {Site} blocked?");
                Ui.Ask($"{n}: is www.{Site} blocked too?");
                Ui.Ask($"{n}: did it need \"Reload policies\" or a restart?");
            }
        }
        finally { Remove(); }
        Ui.Say("  The rules are gone again.");
        foreach (var n in use) Ui.Ask($"{n}: does {Site} open again (after \"Reload policies\" if needed)?");
    }
}
