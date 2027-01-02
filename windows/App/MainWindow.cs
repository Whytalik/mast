using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using Mast.Core;

namespace Mast.App;

/// The window: the pass with the countdown on the left, one of three pages on the right, or the first launch.
sealed class MainWindow : Window
{
    readonly Model model;
    readonly Breaks breaks;
    readonly HashSet<SiteGroup> open = [];
    readonly Panel root = new();
    readonly ScrollViewer page = new() { VerticalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Auto };
    readonly TextBlock time = Ui.Figure("", 84), caption = Ui.Soft(""), call = Ui.Text("");
    readonly Border progress = new() { Height = 3, CornerRadius = new(1.5), Background = Ink.Signal, HorizontalAlignment = HorizontalAlignment.Left };
    readonly StackPanel callRow;
    string shownTab = "";
    bool closeAsked, someoneElse, keepText = true;
    int Step;
    int? picked;
    public void Go(int step) { Step = step; Draw(); }
    public void Expand(int group) { open.Add(model.Draft.Groups[group]); Draw(); }

    public MainWindow(Model model, Breaks breaks)
    {
        (this.model, this.breaks) = (model, breaks);
        (Title, Width, Height, MinWidth, MinHeight) = ("Mast", 960, 640, 860, 600);
        Background = Ink.Ground;
        Content = root;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        callRow = Ui.Row(9, Ui.Icon(Glyph.Phone, 12, Ink.Signal), call).With(r => r.Margin = new(0, 14, 0, 0));
        model.Changed += Draw;
        breaks.Ticked += Tick;
        Closing += (_, e) =>
        {
            if (model.Edited && model.Saved.SetupDone && !closeAsked) { closeAsked = e.Cancel = true; model.Error = "Not saved yet. Close again to drop the changes."; Draw(); }
        };
        Closed += (_, _) => { model.Changed -= Draw; breaks.Ticked -= Tick; model.Lock(); };
        foreach (var e in new RoutedEvent[] { PointerPressedEvent, PointerWheelChangedEvent, KeyDownEvent })
            AddHandler(e, (object? _, RoutedEventArgs _) => model.Touched = DateTime.UtcNow, RoutingStrategies.Tunnel, handledEventsToo: true);
        KeyDown += Keys;
        Draw(); Tick();
    }

    void Keys(object? _, KeyEventArgs e)
    {
        if (e.KeyModifiers != KeyModifiers.Control || model.Sheet != Sheet.None || !model.Saved.SetupDone) return;
        var i = e.Key - Key.D1;
        if (i is >= 0 and < 3) { model.Tab = Pages[i].Name; Draw(); }
        else if (e.Key == Key.S && model.Edited) _ = model.Save();
    }

    static readonly (string Name, string Icon)[] Pages = [("Overview", Glyph.List), ("Blocks", Glyph.Lock), ("Settings", Glyph.Sliders)];

    // MARK: drawing

    /// Draws everything again and puts back the focus, the scroll position and what is being typed.
    void Draw()
    {
        var held = FocusManager?.GetFocusedElement() as Control;
        var focus = held?.Name;
        var keep = keepText; keepText = true;
        var (typed, caret) = held is TextBox t ? (t.Text, t.CaretIndex) : (null, 0);
        var scroll = shownTab == model.Tab ? page.Offset : default;
        shownTab = model.Tab;
        foreach (var c in new Control[] { time, caption, progress, callRow, page }) (c.Parent as Panel)?.Children.Remove(c);
        if (progress.Parent is Border b) b.Child = null;
        root.Children.Clear();
        var main = model.Saved.SetupDone ? Main() : Setup();
        main.IsEnabled = model.Sheet == Sheet.None;
        root.Children.Add(main);
        if (model.Sheet != Sheet.None) root.Children.Add(new PinSheet(model));
        else if (focus != null || scroll != default)
            Dispatcher.UIThread.Post(() =>
            {
                page.Offset = scroll;
                if (focus == null || Find(root, focus) is not { } c) return;
                c.Focus(held is TextBox ? NavigationMethod.Unspecified : NavigationMethod.Tab);
                if (c is TextBox box) { if (keep) box.Text = typed; box.CaretIndex = caret; }
            }, DispatcherPriority.Loaded);
        Tick();
    }

    static Control? Find(Avalonia.Visual v, string name) =>
        Avalonia.VisualTree.VisualExtensions.GetVisualDescendants(v).OfType<Control>().FirstOrDefault(c => c.Name == name);

    void Tick()
    {
        if (!model.Edited) closeAsked = false;
        (time.Text, caption.Text) = (breaks.Time, breaks.Caption);
        time.FontSize = breaks.Time.Length > 5 ? 54 : 77;
        progress.Width = 196 * breaks.Progress;
        callRow.IsVisible = breaks.Call;
        call.Text = model.State.DeferCalls ? "On a call. The break will wait." : "On a call";
    }

    Control Main()
    {
        var tabs = Ui.Row(22, [.. Pages.Select(p =>
        {
            var on = model.Tab == p.Name;
            var face = new Border { BorderThickness = new(0, 0, 0, 2), BorderBrush = on ? Ink.Signal : Brushes.Transparent, Height = 32, Background = Brushes.Transparent,
                Child = Ui.Row(7, Ui.Icon(p.Icon, 13, on ? Ink.Signal : Ink.Soft), Ui.Text(p.Name, 14, on ? Ink.Text : Ink.Soft, on)) };
            return (Control)new InkButton(face, () => { model.Tab = p.Name; Draw(); }, Role.Bare) { Name = "tab " + p.Name }.Called(on ? p.Name + ", current section" : p.Name);
        })]);
        page.Content = model.Tab switch { "Blocks" => Blocks(), "Settings" => Settings(), _ => Overview() };
        page.Padding = new(0, 0, 14, 0);
        var right = new DockPanel { Margin = new(40, 0, 0, 0) };
        DockPanel.SetDock(tabs, Dock.Top); tabs.Margin = new(0, 0, 0, 22);
        right.Children.Add(tabs);
        if (model.Edited || model.Error != null) { var bar = SaveBar(); DockPanel.SetDock(bar, Dock.Bottom); bar.Margin = new(0, 16, 14, 0); right.Children.Add(bar); }
        right.Children.Add(page);
        var all = new DockPanel { Margin = new(32, 28, 26, 32) };
        var pass = PassView(); DockPanel.SetDock(pass, Dock.Left);
        all.Children.Add(pass); all.Children.Add(right);
        return all;
    }

    Control PassView()
    {
        const double tear = 78;
        static Control Fact(string icon, string name, string value) => Ui.Ends(Ui.Row(9, Ui.Icon(icon, 12).With(i => i.Width = 16), Ui.Soft(name)), Ui.Text(value));
        // "Block again" lies where "Day off" was, which only asks: a double click never spends an unblock
        InkButton Wide(string name, string text, Action click, bool on = true) => new(text, click) { Name = name, HorizontalAlignment = HorizontalAlignment.Stretch, IsEnabled = on && !model.Busy };
        var pause = model.OffUntil != null
            ? Ui.Column(8, Wide("enable", "Block again", () => _ = model.BlockAgain()))
            : model.Locked ? Ui.Column(8) : Ui.Column(8, Wide("disable", model.UnblocksLeft > 0 ? $"Unblock 1 h ({model.UnblocksLeft} left)" : "No unblocks left",
                    () => _ = model.Disable(), model.UnblocksLeft > 0),
                Wide("day off", $"Day off ({model.DaysOffLeft} left)", () => Show(Sheet.DayOff), model.DaysOffLeft > 0));
        var top = Ui.Column(0, time.With(t => t.LineHeight = 84), caption, new Border { Height = 3, CornerRadius = new(1.5), Background = Ink.Line, Child = progress, Margin = new(0, 14, 0, 0) }, callRow);
        var facts = Ui.Column(8, Fact(Glyph.Timer, "Work", $"{model.Saved.Work} min"), Fact(Glyph.Cup, "Break", $"{model.Saved.Rest} min"),
            Fact(Glyph.Check, "Breaks today", $"{model.State.Today}"), Fact(Glyph.Lock, "PIN", model.PinSet ? "On" : "Off"), pause.With(d => d.Margin = new(0, 6, 0, 0)));
        var stub = new Panel { Height = tear, Children = { Pass.Tear(false), new InkButton("Take a break now", breaks.Take) { Name = "break", HorizontalAlignment = HorizontalAlignment.Stretch, VerticalAlignment = VerticalAlignment.Center } } };
        var inside = new DockPanel { Margin = new(20, 14, 20, 0) };
        DockPanel.SetDock(top, Dock.Top); DockPanel.SetDock(stub, Dock.Bottom); DockPanel.SetDock(facts, Dock.Bottom);
        facts.Margin = new(0, 0, 0, 14);
        inside.Children.Add(top); inside.Children.Add(stub); inside.Children.Add(facts); inside.Children.Add(new Panel());
        var slip = new Border { Width = 236, Background = Ink.Raised, Child = inside };
        slip.SizeChanged += (_, e) => slip.Clip = Pass.Shape(e.NewSize, tear, false, 7, 12);
        return slip;
    }

    Control SaveBar() => Ui.Ends(Ui.Text(model.Error ?? "Changes are not saved yet", 14, model.Error == null ? Ink.Text : Ink.Stop, true).With(t => AutomationProperties.SetLiveSetting(t, AutomationLiveSetting.Polite)),
        model.Edited
            ? [new InkButton("Discard", () => { model.Draft = model.Saved.Copy(); model.Error = null; Draw(); }) { Name = "discard" },
               new InkButton(model.Busy ? "Saving…" : "Save", () => _ = model.Save(), Role.Main) { Name = "save", IsEnabled = !model.Busy }]
            : [new InkButton("OK", () => { model.Error = null; Draw(); }) { Name = "ok" }]);

    IEnumerable<Control> Notes()
    {
        static Control Line(string icon, IBrush color, string text, Control? act = null) =>
            Ui.Ends(Ui.Ends(Ui.Text(text, strong: true)).With(p => { var i = Ui.Icon(icon, 14, color); i.Margin = new(0, 0, 14, 0); DockPanel.SetDock(i, Dock.Left); p.Children.Insert(0, i); }), act == null ? [] : [act]);
        if (model.Down) yield return Line(Glyph.Warning, Ink.Stop, "The Mast service is not running, so limits may not hold. Install Mast again.");
        else if (model.Trouble != null) yield return Line(Glyph.Warning, Ink.Stop, "Mast could not close everything. It keeps trying. " + model.Trouble);
        if (model.State.PinExpected && !model.PinSet)
            yield return Line(Glyph.Warning, Ink.Stop, "There is no PIN yet, so anyone can change the limits.", new InkButton("Set a PIN", () => Show(Sheet.Create)) { Name = "set pin" });
        if (model.Locked) yield return Line(Glyph.Lock, Ink.Signal, "Changes need the PIN.", new InkButton("Enter PIN", () => Show(Sheet.Enter)) { Name = "enter pin" });
    }

    void Show(Sheet s) { model.Sheet = s; Draw(); }

    // MARK: overview

    static string When(BoardEvent e) => e.Detail + (e.Until is { } u ? " until " + Ui.At(u) : "");

    Control Overview()
    {
        var rows = new StackPanel();
        foreach (var n in Notes()) rows.Children.Add(n.With(c => c.Margin = new(0, 0, 0, 14)));
        var events = breaks.Events();
        if (events.Count == 0) rows.Children.Add(Ui.Card(Ui.Heading("Nothing planned for the next 24 hours", "Turn on breaks or blocks in the other sections.")));
        foreach (var e in events)
        {
            var color = e.Kind is EventKind.Free or EventKind.Open ? Ink.Signal : Ink.Text;
            var icon = e.Kind switch { EventKind.Rest => Glyph.Cup, EventKind.Free => Glyph.Sun, EventKind.Open => Glyph.Unlock, _ => Glyph.Lock };
            var name = Ui.Text(e.Title, 15, strong: e == events[0]).With(t => { t.TextWrapping = TextWrapping.NoWrap; t.TextTrimming = TextTrimming.CharacterEllipsis; });
            var left = Ui.Row(0, Ui.Icon(icon, 14, color).With(i => i.Width = 34), Ui.Figure(Ui.At(e.Date), 22, color).With(f => f.Width = 72));
            var row = Ui.Ends(name, Ui.Soft(When(e)));
            DockPanel.SetDock(left, Dock.Left); row.Children.Insert(0, left);
            rows.Children.Add(new Border { Height = 44, BorderBrush = Ink.Line, BorderThickness = new(0, 0, 0, 1), Child = row });
        }
        var today = DateTime.Now.Date;
        var monday = today.AddDays(1 - Schedule.Weekday(DateTimeOffset.Now));
        var week = new Avalonia.Controls.Primitives.UniformGrid { Rows = 1, Margin = new(0, 22, 0, 0) };
        week.Children.Add(Ui.Soft("This week", 12));
        for (var i = 0; i < 7; i++)
        {
            var d = monday.AddDays(i);
            var count = d > today ? "–" : $"{model.State.History.GetValueOrDefault(State.Key(d))}";
            week.Children.Add(Ui.Column(0, Ui.Figure(count, 22, d == today ? Ink.Signal : null).With(t => t.HorizontalAlignment = HorizontalAlignment.Center),
                Ui.Soft(Controls.Day(i + 1)[..3], 11).With(t => t.HorizontalAlignment = HorizontalAlignment.Center)));
        }
        rows.Children.Add(week);
        return rows;
    }

    // MARK: blocks

    Control Blocks()
    {
        var c = model.Draft;
        var own = Ui.Column(10, [.. c.Groups.Select(Group), Adult(),
            new InkButton(Ui.Row(8, Ui.Icon(Glyph.Plus, 11, Ink.Text), Ui.Text("Add a group", strong: true)), () => { var g = new SiteGroup { Name = "New group" }; c.Groups.Add(g); open.Add(g); Draw(); })
                { Name = "add group", HorizontalAlignment = HorizontalAlignment.Left }.Called("Add a group")]);
        own.IsEnabled = !model.Locked;
        return Ui.Column(10, [.. Notes(), own]);
    }

    Control Adult()
    {
        var c = model.Draft;
        return Ui.Card(Controls.Switch("Adult sites, the 540 most visited. Closed at all hours.", c.Adult, v => { c.Adult = v; Draw(); }), c.Adult ? Sites("Add a site that is missing", c.AdultSites) : null);
    }

    Control Group(SiteGroup g)
    {
        var shown = open.Contains(g);
        var closed = g.Enabled && model.OffUntil == null && g.Blocked(DateTimeOffset.Now, model.Draft.Free);
        var status = !g.Enabled ? "Off" : closed ? "Closed" : "Open";
        var color = status == "Open" ? Ink.Signal : Ink.Soft;
        var title = Ui.Text(g.Name == "" ? "No name" : g.Name, 15, strong: true);
        var count = Ui.Soft($"{g.Domains.Count} site{(g.Domains.Count == 1 ? "" : "s")}", 12);
        var id = model.Draft.Groups.IndexOf(g);
        var head = new InkButton(new Border { Background = Brushes.Transparent, MinHeight = 48, Child = Ui.Ends(Ui.Row(12, title, count),
                Ui.Row(7, g.Enabled ? Ui.Icon(closed ? Glyph.Lock : Glyph.Unlock, 12, color) : null, Ui.Text(status, 13, color)), Ui.Icon(shown ? Glyph.Up : Glyph.Down, 10)) },
            () => { if (!open.Remove(g)) open.Add(g); Draw(); }, Role.Bare) { Name = $"group {id}", HorizontalAlignment = HorizontalAlignment.Stretch }.Called($"{g.Name}, {status}, {(shown ? "hide" : "show")} the details");
        var all = Ui.Column(0, head);
        if (shown)
        {
            static Control Block(string name, params Control?[] what)
            {
                var side = Ui.Soft(name).With(t => { t.Width = 92; t.VerticalAlignment = VerticalAlignment.Top; t.Margin = new(0, 5, 0, 0); });
                var row = new DockPanel { Margin = new(0, 14) };
                DockPanel.SetDock(side, Dock.Left);
                row.Children.Add(side); row.Children.Add(Ui.Column(12, what));
                return Ui.Column(0, Ui.Hairline(), row);
            }
            var name = Controls.Field("Group name", g.Name);
            name.Name = $"name {id}"; name.Width = 170; name.MaxLength = 60;
            name.TextChanged += (_, _) => { if (g.Name != name.Text) { g.Name = name.Text ?? ""; Draw(); } };
            var hours = g.Allow.FirstOrDefault(a => a != "free");
            all.Children.Add(Block("Name", Ui.Row(22, name, Controls.Switch("Close this group", g.Enabled, v => { g.Enabled = v; Draw(); }, id))));
            all.Children.Add(Block("Sites", Sites("Add sites, for example youtube.com", g.Domains, id)));
            all.Children.Add(Block("Hours", Ui.Soft("Closed on these days"), Controls.Days(g.Days, Draw, $"group {id}"),
                Controls.Switch("Open during free time", g.Allow.Contains("free"), v => { if (v) g.Allow.Insert(0, "free"); else g.Allow.Remove("free"); Draw(); }, id),
                Controls.Switch("Also open at its own hours", hours != null, v => { g.Allow.RemoveAll(a => a != "free"); if (v) g.Allow.Add("12:00-13:00"); Draw(); }, id),
                hours == null ? null : Strip($"Open hours of {g.Name}", hours, r => { g.Allow.RemoveAll(a => a != "free"); g.Allow.Add(r); })));
            all.Children.Add(Ui.Hairline());
            all.Children.Add(new InkButton("Remove group", () => { model.Draft.Groups.Remove(g); open.Remove(g); Draw(); }, Role.Remove) { HorizontalAlignment = HorizontalAlignment.Right, Margin = new(0, 8) });
        }
        return new Border { Background = Ink.Raised, CornerRadius = new(12), Padding = new(18, 0), Child = all };
    }

    /// Drawing again would take the handle out of the hand that moves it, so only the bar with Save follows at the end.
    Control Strip(string label, string range, Action<string> set)
    {
        var s = new TimeStrip(label, range, set);
        s.PointerReleased += (_, _) => Dispatcher.UIThread.Post(Draw);
        s.KeyUp += (_, e) => { if (e.Key is Key.Left or Key.Right && !shownBar) Draw(); };
        shownBar = model.Edited;
        return s;
    }
    bool shownBar;

    Control Sites(string prompt, List<string> sites, int id = -1)
    {
        var typed = Controls.Field(prompt);
        typed.Name = $"sites {id}";
        void Add() { var n = MastConfig.HostsFrom(typed.Text ?? "").Except(sites).ToList(); if (n.Count == 0) return; sites.AddRange(n); keepText = false; Draw(); }
        typed.KeyDown += (_, e) => { if (e.Key == Key.Enter) { Add(); e.Handled = true; } };
        var add = new InkButton("Add", Add) { Name = $"add {id}", IsEnabled = false };
        typed.TextChanged += (_, _) => add.IsEnabled = MastConfig.HostsFrom(typed.Text ?? "").Count > 0;
        var chips = new WrapPanel { ItemSpacing = 6, LineSpacing = 6 };
        foreach (var d in sites)
            chips.Children.Add(new InkButton(new Border { Background = Ink.Faint, CornerRadius = new(5), Height = 24, Padding = new(10, 0), Child = Ui.Row(7, Ui.Text(d, 12), Ui.Icon(Glyph.Cross, 9)) },
                () => { sites.Remove(d); Draw(); }, Role.Bare).Called("Remove " + d));
        return Ui.Column(12, Ui.Ends(typed, add), sites.Count == 0 ? null : Ui.Soft("Pages that are already open may keep working until you reload them.", 12), sites.Count == 0 ? null : chips);
    }

    // MARK: settings

    Control Rhythm()
    {
        var c = model.Draft;
        return Ui.Row(36, Controls.Stepper("Work", c.Work, 10, 180, 5, v => { c.Work = v; Draw(); }), Controls.Stepper("Break", c.Rest, 1, 60, 1, v => { c.Rest = v; Draw(); }));
    }

    Control[] FreeTime()
    {
        var c = model.Draft;
        return [.. new[] { Controls.Switch("Free time, every day", c.Free.Count > 0, v => { c.Free = v ? ["19:00-21:00"] : []; Draw(); }),
            c.Free.Count > 0 ? Strip("Free time", c.Free[0], r => c.Free[0] = r) : null,
            Ui.Soft("No breaks, and groups marked “Open during free time” are open.") }.OfType<Control>()];
    }

    Control Unblocks()
    {
        if (model.Locked) picked = null;
        var value = picked ?? model.NextLimit ?? model.UnblockLimit;
        var change = model.NextLimit != null ? null : new InkButton("Change from 04:00", async () => { await model.SetLimit(value); picked = null; Draw(); })
            { Name = "change limit", VerticalAlignment = VerticalAlignment.Center, IsEnabled = value != model.UnblockLimit && !model.Busy };
        var card = Ui.Card(Ui.Heading("Unblocks", model.NextLimit is { } next ? $"{model.UnblockLimit} until 04:00, then {next}. It can be changed again after that."
                : "How often a day everything may be opened for an hour. A change counts from the next 04:00, and only one a day is possible."),
            Ui.Row(22, Controls.Stepper("Unblocks", value, 0, Pauses.Most, 1, v => { picked = v; Draw(); }, "a day", titled: false), change));
        card.IsEnabled = !model.Locked && model.NextLimit == null;
        return card;
    }

    Control Settings()
    {
        var c = model.Draft;
        var s = model.State;
        var limits = Ui.Column(10, Ui.Card(Ui.Heading("Rhythm"), Rhythm(), Ui.Row(14, Ui.Soft("Breaks on"), Controls.Days(c.BreakDays, Draw, "breaks"))), Ui.Card(FreeTime()));
        limits.IsEnabled = !model.Locked;
        var note = model.ResetAt is { } r ? $"The PIN will be removed at {Ui.At(r)} on {Controls.Day(Schedule.Weekday(DateTimeOffset.FromUnixTimeSeconds(r).ToLocalTime()))}. All limits stay until then."
            : model.PinSet && model.Phone ? "Limits change only with the PIN. A forgotten PIN is reset with a code from the paired phone, or by an administrator."
            : model.PinSet && model.Guarded ? "Limits change only with the PIN. A forgotten PIN is reset by an administrator, so the person you limit needs a standard account."
            : model.PinSet ? "Limits change only with the PIN. A forgotten PIN takes 24 hours to reset. Pair the phone of someone you trust, and only their code resets it." : "Give it to someone you trust, and limits change only when they agree. Their phone can then reset a forgotten PIN.";
        Control Own(string label, bool on, Action<bool> set) => Controls.Switch(label, on, v => { set(v); s.Save(); });
        return Ui.Column(10, [.. Notes(), limits, Unblocks(),
            Ui.Card(Ui.Heading("PIN", note), Ui.Row(8,
                    model.ResetAt == null ? null : new InkButton("Cancel the reset", () => _ = model.CancelReset()),
                    new InkButton(model.PinSet ? "Change PIN" : "Set a PIN", () => Show(Sheet.Create)) { Name = "pin", IsEnabled = !model.Locked },
                    new InkButton(model.Phone ? "Unpair the phone" : "Pair a phone", () => { if (model.Phone) _ = model.UnpairPhone(); else model.StartPairing(); })
                        { Name = model.Phone ? "unpair" : "pair", IsEnabled = model.PinSet && !model.Locked && !model.Busy },
                    model.PinSet ? null : Ui.Soft("Set a PIN first."),
                    model.PinSet && !model.Locked ? new InkButton("Remove PIN", () => Show(Sheet.Remove), Role.Remove) : null),
                model.PinSet && !model.Locked && !model.Phone ? Controls.Switch("Only an administrator can reset it", model.Guarded, v => _ = model.GuardPin(v)) : null),
            Ui.Card(Ui.Heading("During breaks", "These are yours alone and need no PIN."),
                Own("Pause video when a break starts", s.PauseVideo, v => s.PauseVideo = v), Own("Resume it afterwards", s.ResumeVideo, v => s.ResumeVideo = v),
                Own("Wait until a call is over", s.DeferCalls, v => s.DeferCalls = v), Own("Tell me 5 minutes before", s.Warn, v => s.Warn = v),
                new InkButton("Try a 15 second break", breaks.Try) { Name = "try", HorizontalAlignment = HorizontalAlignment.Left }),
            Ui.Card(Ui.Heading("Eye rest", "A banner in the middle of the screen now and then, while you work. It goes away by itself, and you can go on typing."),
                Own("Remind me to rest my eyes", s.EyeRest, v => { s.EyeRest = v; Draw(); }),
                s.EyeRest ? Ui.Row(36, Controls.Stepper("Every", s.EyeEvery, 10, 60, 5, v => { s.EyeEvery = v; s.Save(); }), Controls.Stepper("For", s.EyeSeconds, 10, 60, 5, v => { s.EyeSeconds = v; s.Save(); }, "seconds")) : null,
                new InkButton("Try it", breaks.TryEyes) { Name = "try eyes", HorizontalAlignment = HorizontalAlignment.Left }),
            Ui.Card(Ui.Heading("Test version " + typeof(MainWindow).Assembly.GetName().Version!.ToString(3), "Apps and night time are not in Mast for Windows yet. Tell us what does not work."),
                Ui.Row(8, new InkButton("Report a problem", () => Launcher.LaunchUriAsync(new("https://github.com/Whytalik/mast/issues"))) { HorizontalAlignment = HorizontalAlignment.Left }))]);
    }

    // MARK: first launch

    Control Setup()
    {
        var c = model.Draft;
        Control Choice(string t, string d, bool on, bool other) => new InkButton(
            new Border { BorderBrush = on ? Ink.Signal : Ink.Line, BorderThickness = new(on ? 1.5 : 1), CornerRadius = new(5), Padding = new(16), Background = Brushes.Transparent, Child = Ui.Column(2, Ui.Text(t, 15, strong: true), Ui.Soft(d)) },
            () => { someoneElse = other; Draw(); }, Role.Bare) { Name = t, HorizontalAlignment = HorizontalAlignment.Stretch }.Called($"{t}, {(on ? "chosen" : "not chosen")}. {d}");
        Control[] what = Step switch
        {
            0 => [Ui.Soft("Decide now, while it is easy. Mast keeps to it when it is not."), Choice("For me", "I set my own limits. I can add a PIN later.", !someoneElse, false),
                  Choice("For someone else", "I set the limits and keep the PIN. They need a standard account: an administrator can undo everything.", someoneElse, true)],
            1 => [Ui.Soft("Nothing is closed until you finish here."),
                  .. c.Groups.Select(g => Ui.Card(Controls.Switch(Ui.Column(0, Ui.Text(g.Name, strong: true), Ui.Soft(g.Allow.Contains("free") ? "Open only in free time" : "Closed all day")), g.Enabled, v => { g.Enabled = v; Draw(); }))),
                  Ui.Card(Controls.Switch("Adult sites, the 540 most visited", c.Adult, v => { c.Adult = v; Draw(); })), Ui.Soft("Your own sites and hours: later, under Blocks.")],
            _ => [Rhythm(), Ui.Card(FreeTime())],
        };
        var buttons = Ui.Ends(Step > 0 ? new InkButton("Back", () => { Step--; Draw(); }) { HorizontalAlignment = HorizontalAlignment.Left } : new Panel(), Ui.Soft($"{Step + 1} of 3"),
            new InkButton(Step < 2 ? "Continue" : model.Busy ? "Starting…" : "Start", Next, Role.Main) { Name = "next", IsEnabled = !model.Busy && !model.Down, IsDefault = true });
        page.Content = Ui.Column(14, what); page.Padding = new(0, 0, 14, 0);
        var left = new DockPanel { Width = 460 };
        var title = Ui.Text(new[] { "Who is this computer for?", "Which sites should close?", "What does the day look like?" }[Step], 26, strong: true).With(t => { t.Margin = new(0, 0, 0, 22); AutomationProperties.SetHeadingLevel(t, 1); });
        var bottom = Ui.Column(14, model.Down ? Ui.Text("The Mast service is not running. Install Mast again.", 14, Ink.Stop, true) : model.Error == null ? null : Ui.Text(model.Error, 14, Ink.Stop, true), buttons);
        bottom.Margin = new(0, 22, 0, 0);
        DockPanel.SetDock(title, Dock.Top); DockPanel.SetDock(bottom, Dock.Bottom);
        left.Children.Add(title); left.Children.Add(bottom); left.Children.Add(page);

        var preview = c.Copy(); preview.SetupDone = true;
        var next = Ui.Column(10, [Ui.Soft("Your next 24 hours", 13), .. Board.Events(preview, DateTimeOffset.Now, DateTimeOffset.Now.AddMinutes(c.Work)).Take(7).Select(e =>
            Ui.Row(0, Ui.Figure(Ui.At(e.Date), 20).With(f => { f.Width = 64; f.VerticalAlignment = VerticalAlignment.Top; }), Ui.Column(0, Ui.Text(e.Title, 15), Ui.Soft(When(e), 12))))]);
        var foot = Ui.Soft("Starts when you press Start. You can change it any time" + (someoneElse ? " with the PIN." : ".")).With(t => t.VerticalAlignment = VerticalAlignment.Bottom);
        var right = new DockPanel { Margin = new(64, 0, 0, 0) };
        DockPanel.SetDock(foot, Dock.Bottom);
        right.Children.Add(foot); right.Children.Add(next);
        var all = new DockPanel { Margin = new(52, 44, 52, 40) };
        DockPanel.SetDock(left, Dock.Left);
        all.Children.Add(left); all.Children.Add(right);
        return all;
    }

    async void Next()
    {
        if (Step < 2) { Step++; Draw(); return; }
        model.Draft.SetupDone = true;
        if (!await model.Save()) { model.Draft.SetupDone = false; return; }
        model.State.PinExpected = someoneElse && !model.PinSet;
        model.State.Save();
        if (model.State.PinExpected) Show(Sheet.Create);
    }
}
