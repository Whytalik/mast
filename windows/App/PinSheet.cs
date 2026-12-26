using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Controls.Shapes;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Mast.Core;

namespace Mast.App;

/// A pad for 4 to 8 digits, also from the keyboard.
sealed class PinSheet : UserControl
{
    readonly Model model;
    readonly Sheet mode;
    readonly StackPanel dots = Ui.Row(10);
    readonly TextBlock title = Ui.Text("", 15, strong: true), note = Ui.Soft("");
    readonly InkButton? ok;
    string digits = "";
    string? first;

    bool Asks => mode is Sheet.Enter or Sheet.Disable || mode == Sheet.DayOff && model.Locked;
    bool Types => Asks || mode == Sheet.Create;

    public PinSheet(Model model)
    {
        (this.model, mode) = (model, model.Sheet);
        Focusable = true;
        var all = Ui.Column(14, title, note, dots).With(p => { p.Width = 230; p.HorizontalAlignment = HorizontalAlignment.Center; });
        dots.HorizontalAlignment = title.HorizontalAlignment = HorizontalAlignment.Center;
        note.TextAlignment = TextAlignment.Center; note.MinHeight = 40;
        AutomationProperties.SetLiveSetting(note, AutomationLiveSetting.Assertive);
        if (mode == Sheet.Remove) all.Children.Add(new InkButton("Remove PIN", async () => { if (await model.RemovePin()) Close(); else Say(model.Error); }, Role.Main));
        else if (!Types) all.Children.Add(new InkButton("Start the day off", async () => { if (await model.StartDayOff()) Close(); else Say(model.Error); }, Role.Main) { Name = "start day off", HorizontalAlignment = HorizontalAlignment.Center, IsEnabled = !model.Busy });
        else
        {
            var pad = new Grid { ColumnDefinitions = new("*,*,*"), RowDefinitions = new("Auto,Auto,Auto,Auto"), ColumnSpacing = 8, RowSpacing = 8, HorizontalAlignment = HorizontalAlignment.Center };
            foreach (var (k, i) in new[] { "1", "2", "3", "4", "5", "6", "7", "8", "9", "delete", "0", "OK" }.Select((k, i) => (k, i)))
            {
                var face = new Border { Width = 64, Height = 40, CornerRadius = new(5), Background = k == "OK" ? Ink.Signal : Ink.Faint,
                    Child = (k == "delete" ? Ui.Icon(Glyph.Delete, 14, Ink.Text) : Ui.Text(k, 15, k == "OK" ? Ink.Ground : Ink.Text, true)).With(t => t.HorizontalAlignment = HorizontalAlignment.Center) };
                var b = new InkButton(face, () => Press(k), Role.Bare) { Focusable = false }.Called(k == "delete" ? "Delete" : k);
                if (k == "OK") ok = b;
                Grid.SetColumn(b, i % 3); Grid.SetRow(b, i / 3);
                pad.Children.Add(b);
            }
            all.Children.Add(pad);
            if (Asks && model.Guarded) all.Children.Add(Link("Forgot it? Reset as an administrator", async () => { if (await model.AdminReset()) Close(); else Say(model.Error); }));
            else if (Asks && model.ResetAt == null) all.Children.Add(Link("Forgot it? Reset in 24 hours", async () => Say(await model.Forgot() ? "The PIN will be removed in 24 hours. Limits stay until then." : model.Error)));
        }
        all.Children.Add(new InkButton("Cancel", Close) { HorizontalAlignment = HorizontalAlignment.Center });
        var shade = new Border { Background = Ink.Ground, Opacity = 0.86 };
        shade.PointerPressed += (_, _) => Close();
        Content = new Panel { Children = { shade, new Border { Background = Ink.Raised, BorderBrush = Ink.Line, BorderThickness = new(1), CornerRadius = new(12), Padding = new(30),
            HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Child = all } } };
        KeyDown += (_, e) =>
        {
            var d = e.Key is >= Key.D0 and <= Key.D9 ? e.Key - Key.D0 : e.Key is >= Key.NumPad0 and <= Key.NumPad9 ? e.Key - Key.NumPad0 : -1;
            if (d >= 0) Press($"{d}"); else if (e.Key == Key.Back) Press("delete"); else if (e.Key == Key.Enter && e.Source == this) Press("OK"); else if (e.Key == Key.Escape) Close(); else return;
            e.Handled = true;
        };
        AttachedToVisualTree += (_, _) => Avalonia.Threading.Dispatcher.UIThread.Post(() => Focus());
        Show();
    }

    static InkButton Link(string s, Action click) => new InkButton(Ui.Text(s).With(t => { t.TextDecorations = TextDecorations.Underline; t.TextAlignment = TextAlignment.Center; }), click, Role.Bare) { HorizontalAlignment = HorizontalAlignment.Center }.Called(s);

    void Close() { model.Sheet = Sheet.None; model.Error = null; model.Touch(); }

    /// The window draws the sheet anew after each request, so what it says is kept with the class.
    static string? said;
    void Say(string? s) { said = s; model.Error = null; model.Touch(); }

    void Show()
    {
        title.Text = mode switch { Sheet.Enter or Sheet.Disable => "Enter the PIN", Sheet.DayOff => Asks ? "Enter the PIN" : "Take a day off?", Sheet.Remove => "Remove the PIN?", _ => first == null ? "New PIN" : "Repeat the PIN" };
        var hint = mode switch
        {
            Sheet.Enter => model.ResetAt == null ? "Settings stay open until you close the window." : "A reset is on its way. The PIN still works.",
            Sheet.Disable => $"Everything opens for an hour, and no breaks come. {model.UnblocksLeft} left today.",
            Sheet.DayOff => (DateTime.Now.Hour < Pauses.NewDay ? "It would end at 04:00 this morning already." : "Everything is open until 04:00, and no breaks come.") + $" {model.DaysOffLeft} left this year.",
            Sheet.Remove => "Anyone at this computer will be able to change the limits.",
            _ => "4 to 8 digits.",
        };
        (note.Text, note.Foreground) = said == null ? (hint, Ink.Soft) : (said, Ink.Stop);
        said = null;
        ShowDots();
    }

    void ShowDots()
    {
        dots.IsVisible = Types;
        dots.Children.Clear();
        for (var i = 0; i < 8; i++) dots.Children.Add(new Ellipse { Width = 9, Height = 9, Fill = i < digits.Length ? Ink.Signal : Ink.Line, Opacity = i < 4 || i < digits.Length ? 1 : 0.5 });
        dots.Called($"{digits.Length} digits entered");
        if (ok != null) ok.IsEnabled = digits.Length >= 4 && !model.Busy;
    }

    async void Press(string k)
    {
        if (!Types || model.Busy) return;
        if (k == "delete") { if (digits != "") digits = digits[..^1]; ShowDots(); return; }
        if (k != "OK") { if (digits.Length < 8) digits += k; ShowDots(); return; }
        if (digits.Length < 4) return;
        var entered = digits;
        digits = "";
        if (Asks) { if (await (mode switch { Sheet.Disable => model.Disable(entered), Sheet.DayOff => model.StartDayOff(entered), _ => model.Unlock(entered) })) Close(); else Say(model.Error); }
        else if (first == null) { first = entered; Show(); }
        else if (first != entered) { first = null; said = "The two did not match. Start again."; Show(); }
        else if (await model.SetPin(entered)) Close();
        else Say(model.Error);
    }
}
