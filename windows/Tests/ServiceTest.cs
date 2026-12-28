using System.Diagnostics;
using System.Text;
using System.Text.Json.Nodes;
using Mast.Core;
using Microsoft.Win32;

namespace Mast.Tests;

/// The real service against a folder, a hosts file and a registry key of its own. Runs on Windows only.
[System.Runtime.Versioning.SupportedOSPlatform("windows")]
static class ServiceTest
{
    public static async Task Run(string exe, Action<string, bool> check)
    {
        var dir = Directory.CreateTempSubdirectory("mast-").FullName;
        string hosts = Path.Combine(dir, "hosts"), key = @"Software\MastTest-" + Guid.NewGuid().ToString("N"), pipe = "mast-test-" + Guid.NewGuid().ToString("N");
        const string original = "# mine\r\n127.0.0.1 localhost\r\n";
        File.WriteAllText(hosts, original, Encoding.Latin1);
        using (var k = Registry.CurrentUser.CreateSubKey(key + @"\Google\Chrome\URLBlocklist")) k.SetValue("1", "admin.example");
        using (var k = Registry.CurrentUser.CreateSubKey(key + @"\Microsoft\Edge")) k.SetValue("DnsOverHttpsMode", "secure");

        Process Start(params string[] more) => Process.Start(new ProcessStartInfo(exe, ["--dir", Path.Combine(dir, "data"), "--hosts", hosts, "--registry", key, "--pipe", pipe, .. more]) { UseShellExecute = false })!;
        string Hosts() { using var f = new FileStream(hosts, FileMode.Open, FileAccess.Read, FileShare.ReadWrite); return new StreamReader(f, Encoding.Latin1).ReadToEnd(); }
        string?[] Blocked(string browser) { using var k = Registry.CurrentUser.OpenSubKey(key + @"\" + browser + @"\URLBlocklist"); return k?.GetValueNames().Select(n => k.GetValue(n) as string).ToArray() ?? []; }
        object? Dns(string browser) { using var k = Registry.CurrentUser.OpenSubKey(key + @"\" + browser); return k?.GetValue("DnsOverHttpsMode"); }
        async Task<JsonObject> Ask(string op, JsonObject? body = null) { body ??= []; body["op"] = op; return await Link.Ask(body, pipe) ?? throw new Exception(op + ": no answer"); }
        async Task<string> Error(string op, JsonObject? body = null) => (string)(await Ask(op, body))["error"]!;
        async Task<bool> Soon(Func<bool> f) { for (var i = 0; i < 80; i++) { try { if (f()) return true; } catch (IOException) { } await Task.Delay(100); } return false; }

        var service = Start();
        try
        {
            var state = await Ask("state");
            check("service answers, setup not done, no PIN", !(bool)state["config"]!["setupDone"]! && !(bool)state["pinSet"]!);
            check("hosts untouched before the setup", Hosts() == original);

            var c = new MastConfig { Adult = true, AdultSites = ["own.example"], Free = [], Groups = [new() { Name = "Y", Domains = ["youtube.com"] }] };
            check("settings are accepted", await Error("apply", new() { ["config"] = c.Json() }) == "");
            check("sites close at once", await Soon(() => Hosts().Contains("0.0.0.0 www.youtube.com") && Hosts().Contains("own.example")));
            check("the adult list is short enough for Windows", Hosts().Split('\n').Length is > 1000 and < 9000);
            check("the rest of hosts is as it was", Hosts().StartsWith(original, StringComparison.Ordinal));
            check("Chrome gets the sites, an administrator's entry stays", await Soon(() => Blocked(@"Google\Chrome").Contains("youtube.com")) && Blocked(@"Google\Chrome").Contains("admin.example") && Dns(@"Google\Chrome") as string == "off");
            check("an administrator's DNS rule stays", Dns(@"Microsoft\Edge") as string == "secure");

            check("a PIN is set", await Error("setPin", new() { ["new"] = "1234" }) == "");
            check("settings need the PIN", (await Error("apply", new() { ["config"] = new MastConfig().Json() })).StartsWith("Wrong PIN", StringComparison.Ordinal));
            check("settings with the PIN", await Error("apply", new() { ["config"] = c.Json(), ["pin"] = "1234" }) == "");
            check("a forgotten PIN is reset after a day", await Error("forgot") == "" && (long)(await Ask("state"))["resetAt"]! > DateTimeOffset.UtcNow.ToUnixTimeSeconds() + 86000);
            check("the reset can be called off", await Error("cancelReset") == "" && (await Ask("state"))["resetAt"] == null);
            check("a guarded PIN is not reset", await Error("guardPin", new() { ["pin"] = "1234", ["value"] = true }) == "" && await Error("forgot") != "");

            var secret = PhoneCode.Text([.. "12345678901234567890"u8]);
            string Code(int later) => PhoneCode.Code([.. "12345678901234567890"u8], PhoneCode.Step(DateTimeOffset.UtcNow.ToUnixTimeSeconds()) + later);
            check("a phone is paired with the PIN", await Error("pairPhone", new() { ["secret"] = secret, ["code"] = Code(0) }) != "" && await Error("pairPhone", new() { ["pin"] = "1234", ["secret"] = secret, ["code"] = Code(0) }) == ""
                && await Ask("state") is var paired && (bool)paired["phone"]! && !paired.ToJsonString().Contains(secret) && await Error("forgot") != "");
            var next = Code(1);
            check("its code sets a new PIN, once", await Error("phoneReset", new() { ["code"] = next, ["new"] = "1234" }) != "" && await Error("phoneCode", new() { ["code"] = next }) == ""
                && await Error("phoneReset", new() { ["code"] = next, ["new"] = "1234" }) == "" && await Error("phoneReset", new() { ["code"] = next, ["new"] = "9999" }) != "" && await Error("check", new() { ["pin"] = "1234" }) == "");
            check("unpaired with the PIN", await Error("unpairPhone") != "" && await Error("unpairPhone", new() { ["pin"] = "1234" }) == "" && !(bool)(await Ask("state"))["phone"]!);

            check("blocking off needs the PIN", await Error("disable") != "" && await Error("disable", new() { ["pin"] = "1234" }) == "");
            check("everything opens", await Soon(() => Hosts() == original) && await Soon(() => Blocked(@"Google\Chrome") is ["admin.example"]));
            check("blocked again without the PIN", await Error("enable") == "" && await Soon(() => Hosts().Contains("youtube.com")) && (int)(await Ask("state"))["unblocksLeft"]! == 2);
            check("three a day", await Error("disable", new() { ["pin"] = "1234" }) == "" && await Error("enable") == "" && await Error("disable", new() { ["pin"] = "1234" }) == ""
                && await Error("enable") == "" && (await Error("disable", new() { ["pin"] = "1234" })).StartsWith("No unblocks left", StringComparison.Ordinal));
            check("a new limit needs the PIN and waits", await Error("setLimit", new() { ["value"] = 5 }) != "" && await Error("setLimit", new() { ["value"] = 5, ["pin"] = "1234" }) == ""
                && await Ask("state") is var s && (int)s["unblockLimit"]! == 3 && (int)s["nextLimit"]! == 5 && await Error("setLimit", new() { ["value"] = 4, ["pin"] = "1234" }) != "");
            check("a day off", await Error("dayOff") != "" && await Error("dayOff", new() { ["pin"] = "1234" }) == "" && await Soon(() => Hosts() == original) && (int)(await Ask("state"))["daysOffLeft"]! == 4);
            check("not a second time", await Error("disable", new() { ["pin"] = "1234" }) != "");

            service.Kill(); service.WaitForExit();
            File.Delete(Path.Combine(dir, "data", "off.json"));
            File.WriteAllText(Path.Combine(dir, "data", "blocks.json"), "{ broken");
            service = Start();
            check("after a restart with damaged settings the last good ones hold", await Soon(() => Hosts().Contains("youtube.com")) && (bool)(await Ask("state"))["pinSet"]!);
            check("nonsense does not stop it", await Error("what") != "" && await Ask("state") != null);
        }
        finally { service.Kill(); service.WaitForExit(); }

        var remove = Start("--remove"); remove.WaitForExit();
        check("removing leaves hosts as it was", remove.ExitCode == 0 && Hosts() == original);
        check("removing leaves only the administrator's rules", Blocked(@"Google\Chrome") is ["admin.example"] && Dns(@"Google\Chrome") == null && Dns(@"Microsoft\Edge") as string == "secure"
            && Registry.CurrentUser.OpenSubKey(key + @"\Mozilla") == null && Registry.CurrentUser.OpenSubKey(key + @"\Vivaldi") == null);
        Registry.CurrentUser.DeleteSubKeyTree(key);
        Directory.Delete(dir, true);
    }
}
