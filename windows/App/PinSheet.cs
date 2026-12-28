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

    bool AsksCode => mode == Sheet.Pair || mode == Sheet.Forgot && model.Code == null;
    bool Types => mode is not (Sheet.DayOff or Sheet.Remove);
    int Least => AsksCode ? 6 : 4;
    int Most => AsksCode ? 6 : 8;

    public PinSheet(Model model)
    {
        (this.model, mode) = (model, model.Sheet);
        Focusable = true;
        var all = Ui.Column(14, title, note, dots).With(p => { p.Width = mode == Sheet.Pair ? 450 : 230; p.HorizontalAlignment = HorizontalAlignment.Center; });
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
            if (mode == Sheet.Pair)
            {
                all.Children.Remove(dots);
                var key = Ui.Soft(string.Join(" ", PhoneCode.Text(model.Secret).Chunk(4).Select(c => new string(c))), 12).With(t => { t.Width = 164; t.TextAlignment = TextAlignment.Center; });
                all.Children.Add(Ui.Row(36, Ui.Column(14, new QrCode(PhoneCode.Link(model.Secret)).Called("QR code with the key below"), key), Ui.Column(14, dots, pad)).With(r => r.HorizontalAlignment = HorizontalAlignment.Center));
            }
            else all.Children.Add(pad);
            if (mode == Sheet.Enter && model.Phone) all.Children.Add(Link("Forgot it? Reset with the paired phone", () => { model.Sheet = Sheet.Forgot; model.Code = null; model.Touch(); }));
            else if (mode == Sheet.Enter && model.Guarded || mode == Sheet.Forgot && AsksCode) all.Children.Add(Link(mode == Sheet.Forgot ? "Phone lost? Reset as an administrator" : "Forgot it? Reset as an administrator", async () => { if (await model.AdminReset()) Close(); else Say(model.Error); }));
            else if (mode == Sheet.Enter && model.ResetAt == null) all.Children.Add(Link("Forgot it? Reset in 24 hours", async () => Say(await model.Forgot() ? "The PIN will be removed in 24 hours. Limits stay until then." : model.Error)));
        }
        all.Children.Add(new InkButton(model.Offered ? "Not now" : "Cancel", Close) { Name = "cancel", HorizontalAlignment = HorizontalAlignment.Center });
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

    void Close() { if (model.Offered) (model.Offered, model.SessionPin) = (false, null); model.Sheet = Sheet.None; model.Error = model.Code = null; model.Touch(); }

    /// The window draws the sheet anew after each request, so what it says is kept with the class.
    static string? said;
    void Say(string? s) { said = s; model.Error = null; model.Touch(); }

    void Show()
    {
        title.Text = mode switch { Sheet.Enter => "Enter the PIN", Sheet.DayOff => "Take a day off?", Sheet.Remove => "Remove the PIN?", Sheet.Pair => "Pair a phone", Sheet.Forgot when AsksCode => "Enter the code", _ => first == null ? "New PIN" : "Repeat the PIN" };
        var hint = mode switch
        {
            Sheet.Enter => model.ResetAt == null ? "Settings lock again after 2 minutes without a click." : "A reset is on its way. The PIN still works.",
            Sheet.DayOff => (DateTime.Now.Hour < Pauses.NewDay ? "It would end at 04:00 this morning already." : "Everything is open until 04:00, and no breaks come.") + $" {model.DaysOffLeft} left this year.",
            Sheet.Remove => "Anyone at this computer will be able to change the limits.",
            Sheet.Pair => "Someone you trust scans this with an authenticator app, such as Google Authenticator. Then type the 6 digits their phone shows.",
            Sheet.Forgot when AsksCode => "Ask for the 6 digits the paired phone shows for Mast.",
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
        for (var i = 0; i < Most; i++) dots.Children.Add(new Ellipse { Width = 9, Height = 9, Fill = i < digits.Length ? Ink.Signal : Ink.Line, Opacity = i < Least || i < digits.Length ? 1 : 0.5 });
        dots.Called($"{digits.Length} digits entered");
        if (ok != null) ok.IsEnabled = digits.Length >= Least && !model.Busy;
    }

    async void Press(string k)
    {
        if (!Types || model.Busy) return;
        if (k == "delete") { if (digits != "") digits = digits[..^1]; ShowDots(); return; }
        if (k != "OK") { if (digits.Length < Most) digits += k; ShowDots(); return; }
        if (digits.Length < Least) return;
        var (entered, isNew) = (digits, !model.PinSet);
        digits = "";
        if (mode == Sheet.Enter) { if (await model.Unlock(entered)) Close(); else Say(model.Error); }
        else if (mode == Sheet.Pair) { if (await model.PairPhone(entered)) Close(); else Say(model.Error); }
        else if (AsksCode) { if (!await model.CheckPhone(entered)) Say(model.Error); }
        else if (first == null) { first = entered; Show(); }
        else if (first != entered) { first = null; said = "The two did not match. Start again."; Show(); }
        else if (await (model.Code == null ? model.SetPin(entered) : model.ResetPin(entered))) { if (isNew) model.StartPairing(entered); else Close(); }
        else { model.Code = null; Say(model.Error); }
    }
}

/// Dark on light, because not every authenticator app reads the reverse.
sealed class QrCode : Control
{
    readonly System.Collections.BitArray[] rows;

    public QrCode(string text)
    {
        using var maker = new QRCoder.QRCodeGenerator();
        rows = [.. maker.CreateQrCode(text, QRCoder.QRCodeGenerator.ECCLevel.M).ModuleMatrix];
        (Width, Height) = (164, 164);
        RenderOptions.SetEdgeMode(this, EdgeMode.Aliased);
    }

    public override void Render(DrawingContext g)
    {
        g.DrawRectangle(Ink.Text, null, new RoundedRect(new(Bounds.Size), 5));
        var side = Width / rows.Length;   // the matrix brings its own margin
        for (var y = 0; y < rows.Length; y++)
            for (var x = 0; x < rows.Length; x++)
                if (rows[y][x]) g.FillRectangle(Ink.Ground, new(x * side, y * side, side, side));
    }
}
