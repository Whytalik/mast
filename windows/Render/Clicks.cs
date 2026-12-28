using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Threading;
using Avalonia.VisualTree;
using Mast.App;
using Mast.Core;

namespace Mast.Render;

/// Goes through the real window against the installed service: first launch, typing, a PIN. Changes its settings.
static class Clicks
{
    static int failed;
    static void Check(string what, bool ok) { Console.WriteLine($"{(ok ? "ok  " : "FAIL")} {what}"); if (!ok) failed++; }

    static Task Settle() => Task.Delay(60);
    static async Task<bool> Until(Func<bool> f) { for (var i = 0; i < 100 && !f(); i++) await Settle(); return f(); }

    /// The window needs somebody to deliver its events while the steps wait.
    public static int Run()
    {
        var steps = Steps();
        for (var t = System.Diagnostics.Stopwatch.StartNew(); !steps.IsCompleted; Thread.Sleep(5))
        {
            if (t.Elapsed.TotalSeconds > 60) { Console.WriteLine("FAIL no end after a minute"); return failed + 1; }
            Dispatcher.UIThread.RunJobs();
            AvaloniaHeadlessPlatform.ForceRenderTimerTick();
        }
        return steps.GetAwaiter().GetResult();
    }

    static async Task<int> Steps()
    {
        var model = new Model();
        await model.Refresh();
        Check("the service answers", model.Heard);
        model.Saved.SetupDone = false; model.Draft = model.Saved.Copy();
        var w = new MainWindow(model, new Breaks(model));
        w.Show();
        await Settle();
        Button? Find(string name) => w.GetVisualDescendants().OfType<Button>().FirstOrDefault(b => b.Name == name || AutomationProperties.GetName(b) == name);
        async Task Click(string name)
        {
            await Until(() => Find(name) is { IsEffectivelyEnabled: true });
            if (Find(name) is { IsEffectivelyEnabled: true } b) b.RaiseEvent(new RoutedEventArgs(Button.ClickEvent)); else Check("can press " + name, false);
            await Settle();
        }
        async Task Type(string text) { foreach (var c in text) { w.KeyTextInput($"{c}"); await Settle(); } }
        async Task Digits(string text) { foreach (var c in text) { await Click($"{c}"); } await Click("OK"); }

        await Click("next"); await Click("next"); await Click("next");
        Check("the first launch ends in the window", await Until(() => model.Saved.SetupDone && Find("tab Blocks") != null));

        await Click("tab Blocks"); await Click("add group");
        var id = model.Draft.Groups.Count - 1;
        TextBox Field(string name) => w.GetVisualDescendants().OfType<TextBox>().First(t => t.Name == name);
        Field($"name {id}").Focus(); Field($"name {id}").SelectAll(); await Settle();
        await Type("abc");
        Check($"a name is typed in order ({model.Draft.Groups[id].Name})", model.Draft.Groups[id].Name == "abc");
        Field($"sites {id}").Focus(); await Settle();
        await Type("a.example");
        w.KeyPress(Key.Enter, RawInputModifiers.None, PhysicalKey.Enter, null); await Settle();
        Check("a site is added and the field is empty", model.Draft.Groups[id].Domains is ["a.example"] && Field($"sites {id}").Text is null or "");
        await Click("save");
        Check("the settings are saved", await Until(() => !model.Edited && model.Saved.Groups.Count == id + 1));

        await Click("tab Settings"); await Click("pin");
        await Digits("1234"); await Digits("1235");
        Check("a PIN repeated wrongly is not set", !model.PinSet);
        await Digits("1234"); await Digits("1234");
        Check("the first PIN offers to pair a phone", await Until(() => model.PinSet && !model.Locked && model.Sheet == Sheet.Pair && !model.Busy));
        await Settle(); await Click("cancel");
        Check("a PIN is set and locks the settings", await Until(() => model.PinSet && model.Locked && model.Sheet == Sheet.None));
        await Click("tab Blocks");
        Check("no way to unblock while the PIN locks", Find("disable") == null && Find("day off") == null);
        Check("locked blocks cannot be changed", Find("add group") is { IsEffectivelyEnabled: false });
        await Click("enter pin"); await Digits("0000");
        Check("a wrong PIN says so", await Until(() => w.GetVisualDescendants().OfType<TextBlock>().Any(t => t.Text?.StartsWith("Wrong PIN") == true)) && model.Locked);
        await Digits("1234");
        Check("the right PIN opens them", await Until(() => !model.Locked && model.Sheet == Sheet.None && Find("add group") is { IsEffectivelyEnabled: true }));
        await Click("disable");
        Check("everything is open for an hour", await Until(() => model.OffUntil != null && model.UnblocksLeft == 2 && Find("enable") is { IsEffectivelyEnabled: true }));
        await Click("enable");
        Check("blocked again", await Until(() => model.OffUntil == null && model.UnblocksLeft == 2 && Find("day off") is { IsEffectivelyEnabled: true }));
        model.Touched = DateTime.UtcNow.AddSeconds(-110); model.LockIfIdle();
        Check("open for two minutes", !model.Locked);
        model.Touched = DateTime.UtcNow.AddSeconds(-121); model.LockIfIdle();
        Check("then locked again", model.Locked);
        await Click("enter pin"); await Digits("1234"); await Until(() => !model.Locked);
        await Click("tab Settings"); await Click("pair");
        var secret = model.Secret;
        string Code(int later) => PhoneCode.Code(secret, PhoneCode.Step(DateTimeOffset.UtcNow.ToUnixTimeSeconds()) + later);
        await Digits(Code(0));
        Check("a phone is paired", await Until(() => model.Phone && model.Sheet == Sheet.None));
        model.Lock(); model.Touch(); await Settle();
        await Click("enter pin"); await Click("Forgot it? Reset with the paired phone"); await Digits(Code(1));
        Check("the phone's code is taken", await Until(() => model.Code != null && !model.Busy)); await Settle();
        await Digits("5678"); await Digits("5678");
        Check("a new PIN is set", await Until(() => model.Sheet == Sheet.None && !model.Busy) && model.Locked);
        await Click("enter pin"); await Digits("5678");
        Check("and opens the settings", await Until(() => !model.Locked && model.Sheet == Sheet.None));
        await Click("tab Settings"); await Click("Unblocks more"); await Click("change limit");
        Check("a new limit waits for the next day", await Until(() => model.NextLimit == 4 && model.UnblockLimit == 3));
        await Click("day off");
        Check("a day off asks first", model.Sheet == Sheet.DayOff && model.OffUntil == null);
        await Click("start day off");
        Check("a day off", await Until(() => model.OffUntil != null && model.DaysOffLeft == 4 && model.Sheet == Sheet.None));
        Console.WriteLine($"{failed} failed");
        return failed;
    }
}
