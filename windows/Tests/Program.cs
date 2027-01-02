// The rules, with the same examples as Tests/MastCoreTests. No test package: a list of checks and an exit code.
// With "service <path of Mast.Service.exe>" it tries the real service instead.
using Mast.Core;
using Mast.Tests;

var failed = 0;
void Check(string what, bool ok) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} {what}"); if (!ok) failed++; }
void Same<T>(string what, IEnumerable<T> got, params T[] want) => Check(got.SequenceEqual(want) ? what : $"{what}: got {string.Join(" ", got)}", got.SequenceEqual(want));
if (args is ["service", var exe] && OperatingSystem.IsWindows())
{
    await ServiceTest.Run(exe, Check);
    Console.WriteLine(failed == 0 ? "all passed" : $"{failed} failed");
    return failed;
}
DateTimeOffset At(int day, int h, int m = 0) => new(2026, 3, day, h, m, 0, TimeSpan.Zero);   // 2 March 2026 is a Monday
SiteGroup Group(string name, string[] domains, params string[] allow) => new() { Name = name, Domains = [.. domains], Allow = [.. allow] };

Same("weekdays", [Schedule.Weekday(At(2, 12)), Schedule.Weekday(At(8, 12))], 1, 7);
Same("daytime range", [Schedule.InRange("19:00-21:00", At(2, 18, 59)), Schedule.InRange("19:00-21:00", At(2, 19)), Schedule.InRange("19:00-21:00", At(2, 21))], false, true, false);
Same("range across midnight", [Schedule.InRange("21:00-06:00", At(2, 23)), Schedule.InRange("21:00-06:00", At(2, 5, 59)), Schedule.InRange("21:00-06:00", At(2, 6))], true, true, false);
Check("a broken range is never active", new[] { "", "19:00", "a-b", "19-21", "19:00-99:00" }.All(r => !Schedule.InRange(r, At(2, 20))));

var old = MastConfig.Read("""{"free":["19:00-21:00"],"groups":[{"name":"Y","domains":["y.com"],"allow":["free"]}],"work":"x"}""")!;
Check("an older file gets defaults", old is { SetupDone: true, Adult: true, Work: 50, Rest: 10 });
Same("usual subdomains close", old.BlockedDomains(At(2, 12)), "app.y.com", "m.y.com", "mobile.y.com", "new.y.com", "old.y.com", "web.y.com", "www.y.com", "y.com");
Same("open in free time", old.BlockedDomains(At(2, 20)));
Check("a broken file is refused", MastConfig.Read("{") == null && MastConfig.Read("[]") == null && MastConfig.Read(null) == null);
Check("settings survive writing and reading", MastConfig.Read(old.Encoded())!.Same(old));

var before = new MastConfig { SetupDone = false, Groups = [Group("Y", ["y.com"])] };
Check("nothing before the setup", before.BlockedDomains(At(2, 12)).Count == 0 && !before.BreaksRun(At(2, 12)));

var adult = new MastConfig { Adult = true, AdultSites = [" Bad.Example ", "no/host"] }.Sanitized();
Same("own adult sites are cleaned", adult.AdultSites, "bad.example");
Check("own adult sites close in free time too", adult.BlockedDomains(At(2, 20)).Contains("www.bad.example"));
Same("own adult sites go into the policy", adult.AlwaysBlockedSites(), "bad.example");
adult.Adult = false;
Check("own adult sites follow the switch", adult.BlockedDomains(At(2, 20)).Count + adult.AlwaysBlockedSites().Count == 0);

var week = Group("Y", ["y.com"]); week.Days = [1, 2, 3, 4, 5];
Same("days of a group", [week.Blocked(At(6, 12), []), week.Blocked(At(7, 12), [])], true, false);

var s = new MastConfig { Work = 0, Rest = 999, BreakDays = [0, 3, 3, 9], Free = ["19:00-21:00", "x", "19:00-99:00"], Groups = [Group("A", ["OK.com", "bad host\n0.0.0.0 x"], "free", "junk")] };
s.Groups[0].Icon = "../x";
s = s.Sanitized();
Same("numbers are kept in range", [s.Work, s.Rest], 10, 60);
Same("days are cleaned", s.BreakDays, 3);
Same("ranges are cleaned", s.Free, "19:00-21:00");
Same("sites are cleaned", s.Groups[0].Domains, "ok.com");
Check("allow and icon are cleaned", s.Groups[0].Allow.SequenceEqual(["free"]) && s.Groups[0].Icon == null);

var part = Group("c", ["c.com"]); part.Days = [1, 2];
var off = Group("d", ["d.com"]); off.Enabled = false;
Same("policies hold only what never opens", new MastConfig { Groups = [Group("a", ["www.a.com"]), Group("b", ["b.com"], "free"), part, off] }.AlwaysBlockedSites(), "a.com");

var c = new MastConfig { Groups = [Group("YouTube", ["youtube.com"], "free")] };
var day = Board.Events(c, At(2, 17, 30), At(2, 18), zone: TimeZoneInfo.Utc);
Same("the day in order", day.Select(e => e.Kind), EventKind.Rest, EventKind.Free, EventKind.Open, EventKind.Close);
Check("free time says until when", day[1].Until == At(2, 21));
var open = Board.Events(c, At(2, 20, 40), null, At(2, 21, 40), TimeZoneInfo.Utc);
Check("blocking off hides what will not happen", open[0].Title == "Blocks and breaks" && open[0].Date == At(2, 21, 40));

Same("sites from pasted text", MastConfig.HostsFrom("https://www.YouTube.com/watch?v=1, x.com;x.com\nlocalhost bad_host.com"), "youtube.com", "x.com");
Same("a site in another alphabet", MastConfig.HostsFrom("приклад.укр"), "xn--80aikifvh.xn--j1amh");

foreach (var text in new[] { "127.0.0.1 localhost\r\n", "127.0.0.1 localhost", "", "# a\n\n10.0.0.5 printer\n\n" })
{
    var blocked = HostsText.Render(text, ["youtube.com"], ["a.example", "youtube.com"]);
    Check("hosts section comes, stays and goes", blocked.Contains("0.0.0.0 youtube.com\r\n:: youtube.com\r\n0.0.0.0 a.example\r\n" + HostsText.End)
        && HostsText.Render(blocked, ["youtube.com"], ["a.example"]) == blocked && HostsText.Render(blocked, [], []) == text);
}
Check("a lost end marker costs no other line", HostsText.Without("127.0.0.1 localhost\r\n" + HostsText.Begin + "\r\n0.0.0.0 a.example\r\n:: a.example\r\n10.0.0.5 printer\r\n") == "127.0.0.1 localhost\r\n10.0.0.5 printer\r\n");

var pin = Pin.Create("1234", false);
Check("the right PIN", pin.Verify("1234", 0) == null);
for (var i = 0; i < 4; i++) pin.Verify("0000", 0);
Check("the fifth wrong PIN locks", pin.Verify("0000", 0)!.Contains("Locked") && pin.Verify("1234", 899) != null && pin.Verify("1234", 900) == null);
Check("only 4 to 8 digits", Pin.Valid("1234") && !Pin.Valid("123") && !Pin.Valid("123456789") && !Pin.Valid("12a4"));

var p = new Pauses();
Same("three unblocks a day", new[] { At(1, 10), At(1, 12), At(1, 14), At(1, 16), At(2, 3, 59), At(2, 4) }.Select(t => p.Start(t) == null).ToArray(), true, true, true, false, false, true);
Check("ending early gives nothing back", p.Start(At(2, 4, 30)) != null && p.End(At(2, 4, 30)) == null && !p.Active(At(2, 4, 31)) && p.End(At(2, 4, 31)) != null && p.Left() == 2);
p = new();
Check("a new limit waits for tomorrow", p.Change(5, At(1, 10)) == null && p.Limit == 3 && p.Change(1, At(1, 11)) != null && p.Roll(At(2, 4)) && p.Limit == 5 && p.Change(6, At(2, 5)) != null);
p = new();
Check("a day off lasts until 04:00", p.Start(At(1, 10)) == null && p.StartDayOff(At(1, 10, 30), TimeZoneInfo.Utc) == null && p.StartDayOff(At(1, 11), TimeZoneInfo.Utc) != null && p.Active(At(2, 3, 59)) && !p.Active(At(2, 4)));
Same("five days off a year", Enumerable.Range(2, 5).Select(d => p.StartDayOff(At(d, 10), TimeZoneInfo.Utc) == null).ToArray(), true, true, true, true, false);
var newYear = new DateTimeOffset(2027, 1, 1, 3, 0, 0, TimeSpan.Zero);
Check("new ones in the new year", p.StartDayOff(newYear, TimeZoneInfo.Utc) != null && p.StartDayOff(newYear.AddHours(1), TimeZoneInfo.Utc) == null);
p = new();
Check("clock games gain nothing", p.Start(At(2, 10)) == null && !p.Active(At(2, 9)) && !p.Roll(At(1, 23)) && !p.Roll(At(2, 12)) && p.Left() == 2);
Check("an empty clock battery gives nothing", !p.Roll(new DateTimeOffset(2001, 1, 1, 12, 0, 0, TimeSpan.Zero)) && !p.Roll(At(2, 14)) && p.Left() == 2);
p.Day = "2030-01-01";
Check("a wrong clock is corrected", p.Roll(At(2, 12)) && p.Left() == 2 && p.Roll(At(3, 12)) && p.Left() == 3);

byte[] key = [.. "12345678901234567890"u8];   // RFC 6238, appendix B
Same("known codes of an authenticator", new long[] { 59, 1111111109, 1234567890, 20000000000 }.Select(t => PhoneCode.Code(key, t / 30)), "287082", "081804", "005924", "353130");
Check("the key as text", PhoneCode.Text(key) == "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ" && PhoneCode.Secret(PhoneCode.Text(key))!.SequenceEqual(key) && PhoneCode.Secret("GEZDGNBV") == null && PhoneCode.Secret("gezd!") == null);
var hundred = PhoneCode.Code(key, 100);
Check("a code works once and not for long", PhoneCode.Match(hundred, key, 3000, 0) == 100 && PhoneCode.Match(hundred, key, 3000, 100) == null && PhoneCode.Match(hundred, key, 3059, 0) == 100 && PhoneCode.Match(hundred, key, 3060, 0) == null);
var locked = Pin.Create("1234", false);
Check("a phone is paired with a right code only", locked.Pair(PhoneCode.Text(key), "000000", 3000) != null && locked.Phone == null && locked.Pair(PhoneCode.Text(key), hundred, 3000) == null && locked.VerifyPhone(hundred, 3000) != null);
for (var i = 0; i < 5; i++) locked.Verify("0000", 3000);
Check("mistakes with the PIN do not lock the phone", locked.Verify("1234", 3000) != null && locked.VerifyPhone(PhoneCode.Code(key, 101), 3000) == null);
for (var i = 0; i < 5; i++) locked.VerifyPhone("000000", 3000);
Check("five wrong codes do", locked.VerifyPhone(PhoneCode.Code(key, 102), 3030) != null && locked.VerifyPhone(PhoneCode.Code(key, 131), 3930) == null);

HashSet<string> none = [], chrome = ["chrome.exe"], zoom = ["Zoom.exe"], recorder = ["recorder.exe"];
var calls = new CallTracker();
Same("calls", [calls.Update(recorder, none, false, 0), calls.Update(chrome, chrome, false, 10), calls.Update(none, chrome, false, 800), calls.Update(none, chrome, false, 1000), calls.Update(none, zoom, false, 1001), calls.Update(none, none, true, 1002)],
    false, true, true, false, true, true);
HashSet<string> discord = ["Discord.exe"];
calls = new();
Same("a short gap does not end the call", [calls.Update(discord, discord, false, 0), calls.Update(none, none, false, 3), calls.Update(none, discord, false, 6), calls.Update(none, none, false, 35), calls.Update(none, none, false, 36)],
    true, true, true, true, false);
Same("no hint before a break that waits", [CallTracker.BreakHint(301, false), CallTracker.BreakHint(300, false), CallTracker.BreakHint(300, true), CallTracker.BreakHint(130, false)],
    null, "Break in 5 min", null, "Break in 3 min");

int[] Reminders(int last, int every = 20, Func<int, bool>? runs = null, Func<int, bool>? waits = null)
{
    var e = new EyeRest();
    return [.. Enumerable.Range(0, last + 1).Where(m => e.Due(m * 60, every * 60, runs?.Invoke(m) ?? true, waits?.Invoke(m) ?? false, (50 - m) * 60))];
}
Same("eyes rest twice before a break", Reminders(50), 20, 40);
Same("quiet close to a break", [Reminders(50, 45).Length, Reminders(50, 46).Length], 1, 0);
Check("a late tick five minutes before a break still reminds", new EyeRest(0).Due(1200.9, 1200, true, false, 299.1));
Same("eye rest waits for the end of a call", Reminders(45, waits: m => m is >= 15 and <= 30), 31);
Same("eye rest starts again after a pause", Reminders(45, runs: m => m != 10), 31);
var eyes = new EyeRest(5000);
Same("a clock set back starts eye rest again", [eyes.Due(100, 600, true, false, 3000), eyes.Due(699, 600, true, false, 3000), eyes.Due(700, 600, true, false, 3000)], false, false, true);

Console.WriteLine(failed == 0 ? "all passed" : $"{failed} failed");
return failed;
