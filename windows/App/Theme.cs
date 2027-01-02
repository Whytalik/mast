using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Controls.Presenters;
using Avalonia.Controls.Primitives;
using Avalonia.Controls.Shapes;
using Avalonia.Controls.Templates;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Mast.Core;

namespace Mast.App;

/// Colors, type and controls of DESIGN.md. Dark at all hours: Mast must never light up a room.
static class Ink
{
    static IBrush Of(uint rgb) => new SolidColorBrush(0xFF000000 | rgb).ToImmutable();
    public static readonly IBrush Ground = Of(0x11161D), Raised = Of(0x171D26), Faint = Of(0x202833), Line = Of(0x28313D),
        Text = Of(0xE8EBEE), Soft = Of(0x95A1AF), Signal = Of(0xF0C850), Stop = Of(0xFF8A73), Screen = Of(0x07090D);
}

static class Glyph   // Segoe Fluent Icons, on Windows 10 Segoe MDL2 Assets
{
    public const string List = "\uE8FD", Lock = "\uE72E", Unlock = "\uE785", Sliders = "\uE9E9", Timer = "\uE916", Cup = "\uEC32", Check = "\uE73E",
        Phone = "\uE717", Sun = "\uE706", Plus = "\uE710", Minus = "\uE738", Cross = "\uE711", Down = "\uE70D", Up = "\uE70E", Delete = "\uE750", Warning = "\uE7BA", Globe = "\uE774", Eye = "\uE7B3";
}

static class Ui
{
    static readonly FontFamily icons = new("Segoe Fluent Icons, Segoe MDL2 Assets"), figures = new("Bahnschrift, Segoe UI Variable Display, Segoe UI");

    public static TextBlock Text(string s, double size = 14, IBrush? color = null, bool strong = false) => new()
    {
        Text = s, FontSize = size - 0.5, Foreground = color ?? Ink.Text, FontWeight = strong ? FontWeight.SemiBold : FontWeight.Normal,
        TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center,
    };
    public static TextBlock Soft(string s, double size = 14) => Text(s, size, Ink.Soft);
    public static TextBlock Figure(string s, double size, IBrush? color = null) => new()
    {
        Text = s, FontSize = size * 0.92, FontFamily = figures, FontStretch = FontStretch.Condensed, Foreground = color ?? Ink.Text, VerticalAlignment = VerticalAlignment.Center,
        FontFeatures = [FontFeature.Parse("tnum")],
    };
    public static TextBlock Icon(string g, double size = 13, IBrush? color = null)
    {
        var t = new TextBlock { Text = g, FontFamily = icons, FontSize = size, Foreground = color ?? Ink.Soft, VerticalAlignment = VerticalAlignment.Center };
        AutomationProperties.SetAccessibilityView(t, AccessibilityView.Raw);
        return t;
    }

    public static StackPanel Column(double gap, params Control?[] all) => Stack(Orientation.Vertical, gap, all);
    public static StackPanel Row(double gap, params Control?[] all) => Stack(Orientation.Horizontal, gap, all);
    static StackPanel Stack(Orientation o, double gap, Control?[] all)
    {
        var p = new StackPanel { Orientation = o, Spacing = gap };
        p.Children.AddRange(all.OfType<Control>());
        return p;
    }

    /// The first control takes the room that is left.
    public static DockPanel Ends(Control left, params Control[] right)
    {
        var p = new DockPanel();
        foreach (var r in right.Reverse()) { DockPanel.SetDock(r, Dock.Right); r.Margin = new(r.Margin.Left + 10, r.Margin.Top, r.Margin.Right, r.Margin.Bottom); p.Children.Add(r); }
        p.Children.Add(left);
        return p;
    }

    public static Border Card(params Control?[] all) => new() { Background = Ink.Raised, CornerRadius = new(12), Padding = new(18, 16), Child = Column(14, all) };
    public static StackPanel Heading(string s, string? note = null)
    {
        var t = Text(s, 15, strong: true);
        AutomationProperties.SetHeadingLevel(t, 2);
        return Column(2, t, note == null ? null : Soft(note));
    }
    public static Border Hairline() => new() { Height = 1, Background = Ink.Line };
    public static T With<T>(this T c, Action<T> change) where T : Control { change(c); return c; }
    public static T Called<T>(this T c, string name) where T : Control { AutomationProperties.SetName(c, name); return c; }

    public static string Clock(double seconds)
    {
        var s = Math.Max(0, (int)Math.Ceiling(seconds));
        return s >= 3600 ? $"{s / 3600}:{s / 60 % 60:00}:{s % 60:00}" : $"{s / 60}:{s % 60:00}";
    }
    public static string At(DateTimeOffset d) => d.ToLocalTime().ToString("HH:mm");
    public static string At(long unix) => At(DateTimeOffset.FromUnixTimeSeconds(unix));
}

enum Role { Quiet, Main, Remove, Bare }

/// The button of Avalonia with a look of its own, so that keyboard and screen readers keep working.
sealed class InkButton : Button
{
    protected override Type StyleKeyOverride => typeof(Button);

    public InkButton(object content, Action click, Role role = Role.Quiet)
    {
        var color = role == Role.Main ? Ink.Ground : role == Role.Remove ? Ink.Stop : Ink.Text;
        Content = content is string s ? Ui.Text(s, 14, color, strong: true).With(t => { t.HorizontalAlignment = HorizontalAlignment.Center; t.TextWrapping = TextWrapping.NoWrap; }) : content;
        if (content is string name) this.Called(name);
        Click += (_, _) => click();
        Cursor = new(StandardCursorType.Hand);
        HorizontalContentAlignment = HorizontalAlignment.Stretch;
        FocusAdorner = null;
        Template = new FuncControlTemplate<InkButton>((b, _) =>
        {
            var face = new Border
            {
                Background = role == Role.Main ? Ink.Signal : role == Role.Quiet ? Ink.Faint : Brushes.Transparent, CornerRadius = new(5),
                Padding = role == Role.Bare ? default : new(14, 0), MinHeight = role == Role.Bare ? 0 : 30,
                Child = new ContentPresenter { Content = b.Content, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Stretch },
            };
            var ring = new Border { BorderThickness = new(2), CornerRadius = new(8), Margin = new(-3), IsHitTestVisible = false, BorderBrush = Brushes.Transparent };
            void Show()
            {
                face.Opacity = !b.IsEffectivelyEnabled ? 0.4 : b.IsPressed ? 0.7 : 1;
                ring.BorderBrush = b.Classes.Contains(":focus-visible") ? Ink.Signal : Brushes.Transparent;
            }
            b.PropertyChanged += (_, e) => { if (e.Property == IsPressedProperty || e.Property == IsEffectivelyEnabledProperty) Show(); };
            b.GotFocus += (_, _) => Avalonia.Threading.Dispatcher.UIThread.Post(Show);
            b.LostFocus += (_, _) => Avalonia.Threading.Dispatcher.UIThread.Post(Show);
            Show();
            return new Panel { ClipToBounds = false, Children = { face, ring } };
        });
    }
}

static class Controls
{
    public static Control Switch(object label, bool on, Action<bool> set, int id = -1)
    {
        var knob = new Ellipse { Width = 12, Height = 12, Margin = new(3) };
        var track = new Border { Width = 32, Height = 18, CornerRadius = new(9), BorderThickness = new(1.5), Child = knob, VerticalAlignment = VerticalAlignment.Center };
        var text = label as Control ?? Ui.Text((string)label);
        var name = label as string ?? string.Join(", ", ((Panel)label).Children.OfType<TextBlock>().Select(t => t.Text));
        InkButton b = null!;
        void Show()
        {
            track.Background = on ? Ink.Signal : Brushes.Transparent;
            track.BorderBrush = on ? Ink.Signal : Ink.Soft;
            knob.Fill = on ? Ink.Ground : Ink.Soft;
            knob.Margin = new(1.5);
            knob.HorizontalAlignment = on ? HorizontalAlignment.Right : HorizontalAlignment.Left;
            b.Called($"{name}, {(on ? "on" : "off")}");
        }
        var row = new DockPanel();
        DockPanel.SetDock(track, Dock.Left);
        text.Margin = new(12, 0, 0, 0);
        row.Children.Add(track); row.Children.Add(text);
        b = new InkButton(row, () => { on = !on; Show(); set(on); }, Role.Bare) { Name = $"switch {name} {id}" };
        Show();
        return b;
    }

    static readonly string[] days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];
    public static string Day(int d) => days[d - 1];

    public static Control Days(List<int> chosen, Action changed, string id) => Ui.Row(4, [.. Schedule.AllDays.Select(d =>
    {
        var text = Ui.Text(Day(d)[..3], 13).With(t => t.HorizontalAlignment = HorizontalAlignment.Center);
        var face = new Border { Width = 40, Height = 28, CornerRadius = new(5), Child = text };
        InkButton b = null!;
        void Show()
        {
            var on = chosen.Contains(d);
            face.Background = on ? Ink.Faint : Brushes.Transparent;
            text.Foreground = on ? Ink.Text : Ink.Soft;
            b.Called($"{Day(d)}, {(on ? "chosen" : "not chosen")}");
        }
        b = new InkButton(face, () => { if (!chosen.Remove(d)) chosen.Add(d); chosen.Sort(); Show(); changed(); }, Role.Bare) { Name = $"{id} day {d}" };
        Show();
        return (Control)b;
    })]);

    public static Control Stepper(string label, int value, int low, int high, int step, Action<int> set, string unit = "minutes", bool titled = true)
    {
        var figure = Ui.Figure($"{value}", 32).With(f => f.HorizontalAlignment = HorizontalAlignment.Center);
        InkButton less = null!, more = null!;
        void Show()
        {
            figure.Text = $"{value}"; less.IsEnabled = value > low; more.IsEnabled = value < high;
            less.Called($"{label}, less than {value} {unit}"); more.Called($"{label}, more than {value} {unit}");
        }
        void Move(int d) { value = Math.Clamp(d > 0 ? (value / step + 1) * step : ((value + step - 1) / step - 1) * step, low, high); Show(); set(value); }
        less = new(Ui.Icon(Glyph.Minus, 12, Ink.Text), () => Move(-1)) { Name = label + " less" }; more = new(Ui.Icon(Glyph.Plus, 12, Ink.Text), () => Move(1)) { Name = label + " more" };
        less.VerticalAlignment = more.VerticalAlignment = VerticalAlignment.Center;
        Show();
        return Ui.Column(8, titled ? Ui.Soft(label) : null, Ui.Row(8, less, Ui.Column(0, figure, Ui.Soft(unit, 11).With(t => t.HorizontalAlignment = HorizontalAlignment.Center)).With(p => p.Width = 64), more));
    }

    public static TextBox Field(string prompt, string text = "") => new TextBox
    {
        Text = text, PlaceholderText = prompt, FontSize = 13.5, Foreground = Ink.Text, CaretBrush = Ink.Text, MinHeight = 30, Padding = new(10, 5), CornerRadius = new(5), BorderThickness = new(1),
        VerticalContentAlignment = VerticalAlignment.Center,
    }.Called(prompt);
}

/// A day as a line with two handles, in steps of 15 minutes.
sealed class TimeStrip : UserControl
{
    const int Step = 15;
    readonly string label;
    readonly Action<string> set;
    readonly TextBlock from = Ui.Figure("", 24), to = Ui.Figure("", 24);
    readonly Canvas line = new() { Height = 40, Background = Brushes.Transparent };
    readonly Border bar = new() { Height = 4, CornerRadius = new(2), Background = Ink.Signal };
    readonly Border track = new() { Height = 4, CornerRadius = new(2), Background = Ink.Line };
    readonly Border[] knobs = new Border[2];
    readonly int[] ends;   // the end of a day is 1440

    public TimeStrip(string label, string range, Action<string> set)
    {
        (this.label, this.set) = (label, set);
        var r = Schedule.Range(range) ?? (0, 0);
        ends = [r.Item1, r.Item2 == 0 ? 1440 : r.Item2];
        Canvas.SetTop(track, 8); Canvas.SetTop(bar, 8);
        line.Children.Add(track); line.Children.Add(bar);
        for (var i = 0; i < 9; i++) line.Children.Add(Ui.Soft($"{i * 3 % 24:00}", 10).With(t => { t.Tag = i; Canvas.SetTop(t, 22); }));
        for (var i = 0; i < 2; i++)
        {
            var which = i;
            var k = knobs[i] = new Border
            {
                Width = 26, Height = 26, Background = Brushes.Transparent, Focusable = true, Cursor = new(StandardCursorType.Hand),
                Child = new Ellipse { Width = 14, Height = 16, Fill = Ink.Ground, Stroke = Ink.Text, StrokeThickness = 2 },
            };
            Canvas.SetTop(k, -3);
            k.PointerPressed += (_, e) => { e.Pointer.Capture(k); k.Focus(); };
            k.PointerMoved += (_, e) => { if (Equals(e.Pointer.Captured, k)) Put(which, (int)Math.Round(e.GetPosition(line).X / line.Bounds.Width * 1440 / Step) * Step); };
            k.KeyDown += (_, e) => { if (e.Key is Key.Left or Key.Right) { Put(which, ends[which] + (e.Key == Key.Left ? -Step : Step)); e.Handled = true; } };
            k.GotFocus += (_, _) => ((Ellipse)k.Child!).Stroke = Ink.Signal;
            k.LostFocus += (_, _) => ((Ellipse)k.Child!).Stroke = Ink.Text;
            line.Children.Add(k);
        }
        line.SizeChanged += (_, _) => Place();
        Content = Ui.Column(8, Ui.Row(8, from, Ui.Soft("to"), to), line);
        Show();
    }

    bool Across => ends[0] > ends[1];

    void Put(int which, int at)
    {
        // a range that crosses midnight keeps doing so: its two ends never meet
        at = Across ? which == 0 ? Math.Clamp(at, ends[1] + Step, 1440 - Step) : Math.Clamp(at, Step, ends[0] - Step)
                    : which == 0 ? Math.Clamp(at, 0, ends[1] - Step) : Math.Clamp(at, ends[0] + Step, ends[0] == 0 ? 1440 - Step : 1440);
        if (ends[which] == at) return;
        ends[which] = at;
        Show(); Place();
        set($"{Schedule.Text(ends[0])}-{Schedule.Text(ends[1])}");
    }

    void Show()
    {
        (from.Text, to.Text) = (Schedule.Text(ends[0]), Schedule.Text(ends[1]));
        knobs[0].Called($"{label}, start {from.Text}"); knobs[1].Called($"{label}, end {to.Text}");
    }

    void Place()
    {
        var w = line.Bounds.Width;
        double X(int m) => m / 1440.0 * w;
        track.Width = w;
        if (Across) { bar.Width = w; bar.Background = new LinearGradientBrush { StartPoint = RelativePoint.TopLeft, EndPoint = new(1, 0, RelativeUnit.Relative), GradientStops = Cut(X(ends[1]) / w, X(ends[0]) / w) }; Canvas.SetLeft(bar, 0); }
        else { bar.Background = Ink.Signal; bar.Width = X(ends[1] - ends[0]); Canvas.SetLeft(bar, X(ends[0])); }
        for (var i = 0; i < 2; i++) Canvas.SetLeft(knobs[i], X(ends[i]) - 13);
        foreach (var t in line.Children.OfType<TextBlock>()) Canvas.SetLeft(t, Math.Clamp((int)t.Tag! / 8.0 * w - 7, 0, Math.Max(0, w - 14)));
    }

    static GradientStops Cut(double a, double b)
    {
        Color on = ((ISolidColorBrush)Ink.Signal).Color, off = Colors.Transparent;
        return [new(on, 0), new(on, a), new(off, a), new(off, b), new(on, b), new(on, 1)];
    }
}

static class Pass
{
    /// A slip with a notch on both edges where it tears off; `tear` counts from the bottom, or from the right.
    public static Geometry Shape(Size z, double tear, bool vertical, double notch, double corner)
    {
        Geometry g = new RectangleGeometry(new Rect(z), corner, corner);
        Point[] spots = vertical ? [new(z.Width - tear, 0), new(z.Width - tear, z.Height)] : [new(0, z.Height - tear), new(z.Width, z.Height - tear)];
        foreach (var s in spots) g = new CombinedGeometry(GeometryCombineMode.Exclude, g, new EllipseGeometry(new Rect(s.X - notch, s.Y - notch, 2 * notch, 2 * notch)));
        return g;
    }

    public static Line Tear(bool vertical) => new()
    {
        Stroke = Ink.Line, StrokeThickness = vertical ? 1.5 : 1, StrokeDashArray = [4, 4], Stretch = Stretch.Fill,
        StartPoint = default, EndPoint = vertical ? new(0, 1) : new(1, 0),
        HorizontalAlignment = vertical ? HorizontalAlignment.Left : HorizontalAlignment.Stretch, VerticalAlignment = vertical ? VerticalAlignment.Stretch : VerticalAlignment.Top,
    };
}

/// The mark: a mast with a sail and a yellow rope around it.
sealed class Mark(double size) : Control
{
    protected override Size MeasureOverride(Size _) => new(size, size);
    public override void Render(DrawingContext c) => Draw(c, new Rect(size * 0.1, size * 0.04, size * 0.8, size * 0.92));

    public static void Draw(DrawingContext c, Rect r)
    {
        Point At(double x, double y) => new(r.X + x * r.Width, r.Y + y * r.Height);
        c.DrawRectangle(Ink.Text, null, new Rect(At(0.30, 0), At(0.43, 1)), r.Width * 0.03, r.Width * 0.03);
        var sail = new StreamGeometry();
        using (var s = sail.Open()) { s.BeginFigure(At(0.5, 0.03), true); s.QuadraticBezierTo(At(0.98, 0.22), At(1, 0.55)); s.LineTo(At(0.5, 0.55)); s.EndFigure(true); }
        c.DrawGeometry(Ink.Text, null, sail);
        foreach (var width in new[] { 0.15, 0.085 })
            foreach (var y in new[] { 0.67, 0.80, 0.93 })
                c.DrawLine(new Pen(width > 0.1 ? Ink.Ground : Ink.Signal, r.Width * width, lineCap: PenLineCap.Round), At(0.15, y + 0.035), At(0.58, y - 0.035));
    }
}
