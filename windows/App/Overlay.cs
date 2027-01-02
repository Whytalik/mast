using System.Runtime.InteropServices;
using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;

namespace Mast.App;

/// The break: a dark ticket on almost black, on every display.
sealed class Overlay
{
    readonly List<Window> windows = [];
    readonly List<TextBlock> clocks = [];
    readonly Func<Control> draw;
    string screens = "", time;
    bool done;

    public Overlay(string time, string message, string back, int left, Action postpone)
    {
        this.time = time;
        draw = () => { var (all, clock) = Ticket(this.time, message, back, left, postpone); clocks.Add(clock); return all; };
        Cover();
    }

    static string Layout(Window w) => string.Join(" ", w.Screens.All.Select(s => s.Bounds));

    void Cover()
    {
        var old = windows.ToList();
        windows.Clear(); clocks.Clear();
        var probe = new Window();
        screens = Layout(probe);
        foreach (var s in probe.Screens.All)
        {
            var w = new Window
            {
                Title = "Break", WindowDecorations = WindowDecorations.None, Topmost = true, ShowInTaskbar = false, CanResize = false, Background = Ink.Screen, WindowStartupLocation = WindowStartupLocation.Manual,
                Position = s.Bounds.Position, Width = s.Bounds.Width / s.Scaling, Height = s.Bounds.Height / s.Scaling, Content = draw(),
            };
            w.Closing += (_, e) => { if (!done && windows.Contains(w)) e.Cancel = true; };   // Alt+F4 must not end a break
            w.Show();
            w.WindowState = WindowState.FullScreen;
            windows.Add(w);
        }
        probe.Close();
        foreach (var w in old) w.Close();
        windows.FirstOrDefault()?.Activate();
    }

    public void Tick(string now)
    {
        time = now;
        foreach (var c in clocks) { c.Text = now; c.Called("Time left " + now); }
        if (windows.Count == 0 || Layout(windows[0]) != screens) { Cover(); return; }
        foreach (var w in windows) if (w.WindowState == WindowState.Minimized) w.WindowState = WindowState.FullScreen;
        if (windows.Any(w => w.IsActive)) return;
        foreach (var w in windows) { w.Topmost = false; w.Topmost = true; }   // over a window that went on top in the meantime
        windows[0].Activate();
    }

    public void Close()
    {
        done = true;
        foreach (var w in windows.ToList()) w.Close();
    }

    public static Control Picture(string time, string message, string back, int left) => Ticket(time, message, back, left, () => { }).All;

    static (Control All, TextBlock Clock) Ticket(string time, string message, string back, int left, Action postpone)
    {
        const double stub = 250;
        var clock = Ui.Figure(time, 190).With(c => { c.HorizontalAlignment = HorizontalAlignment.Left; c.LineHeight = 190; });
        static Control Fact(string name, string value) => Ui.Column(2, Ui.Soft(name), Ui.Figure(value, 36));
        var head = Ui.Row(10, Ui.Icon(Glyph.Cup, 18, Ink.Signal), Ui.Text("Break", 18, strong: true));
        var words = Ui.Text(message, 19);
        var main = new DockPanel { Width = 460, Margin = new(40) };
        DockPanel.SetDock(head, Dock.Top); DockPanel.SetDock(words, Dock.Bottom);
        main.Children.Add(head); main.Children.Add(words); main.Children.Add(clock);
        var side = new DockPanel { Width = stub - 60, Margin = new(30, 40) };
        var facts = Ui.Column(22, Fact("Back at", back), Fact("Phone", "Leave it"));
        DockPanel.SetDock(facts, Dock.Top);
        side.Children.Add(facts);
        side.Children.Add(left <= 0 ? new Panel() : Ui.Column(8, Ui.Soft(left == 2 ? "Can wait twice" : "Can wait once more"), new InkButton("Postpone 5 min", postpone) { HorizontalAlignment = HorizontalAlignment.Stretch }).With(p => p.VerticalAlignment = VerticalAlignment.Bottom));
        var all = new DockPanel();
        var tear = new Panel { Width = 2, Margin = new(0, 22), Children = { Pass.Tear(true) } };
        DockPanel.SetDock(main, Dock.Left); DockPanel.SetDock(tear, Dock.Left);
        all.Children.Add(main); all.Children.Add(tear); all.Children.Add(side);
        var hour = DateTime.Now.Hour;
        var slip = new Border { Width = 540 + stub + 2, Height = 380, Background = Ink.Ground, Child = all, Clip = Pass.Shape(new(542 + stub, 380), stub, true, 12, 18), Opacity = hour >= 20 || hour < 7 ? 0.6 : 1 };
        return (new Viewbox { StretchDirection = StretchDirection.DownOnly, Child = slip, Margin = new(24), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center }, clock);
    }
}

/// A short line in the top right corner for 8 seconds; it takes no focus and no clicks.
static class Hint
{
    static readonly List<Window> shown = [];

    public static Control Face(string text) => new Border { Background = Ink.Raised, BorderBrush = Ink.Line, BorderThickness = new(1), CornerRadius = new(10), Padding = new(16, 11), Child = Ui.Text(text, strong: true).With(t => AutomationProperties.SetLiveSetting(t, AutomationLiveSetting.Polite)) };

    public static void Say(string text)
    {
        State.Log("hint: " + text);
        var w = new Window
        {
            Title = text, WindowDecorations = WindowDecorations.None, Topmost = true, ShowInTaskbar = false, ShowActivated = false, CanResize = false, SizeToContent = SizeToContent.WidthAndHeight,
            Background = Brushes.Transparent, TransparencyLevelHint = [WindowTransparencyLevel.Transparent], WindowStartupLocation = WindowStartupLocation.Manual, Content = Face(text), IsHitTestVisible = false,
        };
        w.Opened += (_, _) =>
        {
            if (w.Screens.Primary is not { } s) return;
            var size = PixelSize.FromSize(w.Bounds.Size, s.Scaling);
            w.Position = new(s.WorkingArea.Right - size.Width - 16, s.WorkingArea.Y + 12 + shown.IndexOf(w) * (size.Height + 8));
        };
        shown.Add(w);
        w.Show();
        DispatcherTimer.RunOnce(() => { shown.Remove(w); w.Close(); }, TimeSpan.FromSeconds(8));
    }

    public static void Clear() { foreach (var w in shown.ToList()) w.Close(); shown.Clear(); }
}

/// The reminder to rest the eyes, in the middle of every display. Takes no focus, and clicks go through to what is under it.
static partial class Banner
{
    const int ExStyle = -20, Transparent = 0x20, Layered = 0x80000, NoActivate = 0x8000000, Opaque = 2;
    [LibraryImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] private static partial nint GetStyle(nint window, int index);
    [LibraryImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] private static partial nint SetStyle(nint window, int index, nint value);
    [LibraryImport("user32.dll")] private static partial int SetLayeredWindowAttributes(nint window, uint key, byte alpha, uint flags);

    const string Title = "Rest your eyes", Advice = "Look 6 m away or further, and close them fully a few times.";
    static readonly List<Window> shown = [];

    public static Control Face() => new Border
    {
        Width = 720, Height = 120, Background = Ink.Raised, BorderBrush = Ink.Line, BorderThickness = new(1), CornerRadius = new(12),
        Child = Ui.Row(22, Ui.Icon(Glyph.Eye, 28, Ink.Signal), Ui.Column(4, Ui.Text(Title, 22, strong: true), Ui.Soft(Advice, 17)).With(c => c.VerticalAlignment = VerticalAlignment.Center))
            .With(r => { r.HorizontalAlignment = HorizontalAlignment.Center; AutomationProperties.SetLiveSetting(r, AutomationLiveSetting.Polite); }),
    };

    public static void Say(int seconds)
    {
        Clear();
        State.Log("eye rest");
        var probe = new Window();
        var screens = probe.Screens.All.ToList();
        probe.Close();
        foreach (var s in screens)
        {
            var w = new Window
            {
                Title = Title, WindowDecorations = WindowDecorations.None, Topmost = true, ShowInTaskbar = false, ShowActivated = false, CanResize = false, Width = 720, Height = 120,
                Background = Brushes.Transparent, TransparencyLevelHint = [WindowTransparencyLevel.Transparent], WindowStartupLocation = WindowStartupLocation.Manual, Content = Face(), IsHitTestVisible = false,
                Position = new(s.Bounds.Center.X - (int)(360 * s.Scaling), s.Bounds.Center.Y - (int)(60 * s.Scaling)),
            };
            w.Opened += (_, _) => LetClicksThrough(w);
            shown.Add(w);
            w.Show();
        }
        var mine = shown.ToList();
        DispatcherTimer.RunOnce(() => { foreach (var w in mine.Where(shown.Remove)) w.Close(); }, TimeSpan.FromSeconds(seconds));
    }

    static void LetClicksThrough(Window w)
    {
        if (w.TryGetPlatformHandle()?.Handle is not { } h || h == 0) return;
        SetStyle(h, ExStyle, GetStyle(h, ExStyle) | Transparent | Layered | NoActivate);
        SetLayeredWindowAttributes(h, 0, 255, Opaque);
    }

    public static void Clear() { foreach (var w in shown.ToList()) w.Close(); shown.Clear(); }
}
