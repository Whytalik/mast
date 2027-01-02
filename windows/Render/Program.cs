// Every screen as a PNG with sample data: Render <folder>. Nothing appears on the display.
// Render --clicks goes through the window against the installed service; Render --icon <file.ico> draws the icon of the program.
using Avalonia;
using Mast.Render;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Media.Imaging;
using Avalonia.Threading;
using System.Text;
using Mast.App;
using Mast.Core;

AppBuilder.Configure<MastApp>().UseSkia().UseHarfBuzz().UseHeadless(new AvaloniaHeadlessPlatformOptions { UseHeadlessDrawing = false }).SetupWithoutStarting();

if (args is ["--clicks"]) { Environment.ExitCode = Clicks.Run(); return; }
if (args is ["--icon", var file]) { WriteIcon(file); return; }
var folder = Directory.CreateDirectory(args[0]).FullName;

Model Sample()
{
    var c = MastConfig.Read(File.ReadAllText(args.Length > 1 ? args[1] : "Resources/blocks.default.json"))!;
    c.SetupDone = c.Adult = true; c.AdultSites = ["example.com"];
    foreach (var g in c.Groups) g.Enabled = true;
    var m = new Model { Saved = c, Draft = c.Copy(), PinSet = true, SessionPin = "1234" };
    for (var i = 0; i < 7; i++) m.State.History[State.Key(DateTime.Now.AddDays(-i))] = 3 + i % 4;
    return m;
}

void Shoot(string name, Window w, double height = 0)
{
    if (height > 0) w.Height = height;
    w.Show();
    for (var i = 0; i < 5; i++) { Dispatcher.UIThread.RunJobs(); AvaloniaHeadlessPlatform.ForceRenderTimerTick(); }
    w.CaptureRenderedFrame()!.Save(Path.Combine(folder, name + ".png"), new PngBitmapEncoderOptions());
    w.Content = null; w.Close();
    Console.WriteLine(name);
}

MainWindow Main(Action<Model> change) { var m = Sample(); change(m); var b = new Breaks(m); b.Sample(1420); return new MainWindow(m, b); }

Shoot("overview", Main(m => { }));
Shoot("blocks", Main(m => m.Tab = "Blocks"));
var open = Main(m => m.Tab = "Blocks"); open.Expand(0); Shoot("group", open);
Shoot("off", Main(m => m.OffUntil = DateTimeOffset.UtcNow.ToUnixTimeSeconds() + 3000));
Shoot("day-off", Main(m => m.Sheet = Sheet.DayOff));
Shoot("limit", Main(m => { m.Tab = "Settings"; m.NextLimit = 5; m.UnblocksLeft = 0; }));
Shoot("settings", Main(m => m.Tab = "Settings"));
Shoot("locked", Main(m => { m.Tab = "Blocks"; m.SessionPin = null; }));
Shoot("changed", Main(m => { m.Tab = "Settings"; m.Draft.Work = 45; }));
Shoot("pin", Main(m => { m.SessionPin = null; m.Sheet = Sheet.Enter; }));
Shoot("settings-pin", Main(m => { m.Tab = "Settings"; m.Phone = true; }));
Shoot("settings-eyes", Main(m => { m.Tab = "Settings"; m.State.EyeRest = true; }), 1500);
Shoot("settings-no-pin", Main(m => { m.Tab = "Settings"; m.PinSet = false; m.SessionPin = null; }));
Shoot("pair", Main(m => { m.Secret = [.. "12345678901234567890"u8]; m.Sheet = Sheet.Pair; }));
Shoot("forgot", Main(m => { m.SessionPin = null; m.Phone = true; m.Sheet = Sheet.Forgot; }));
for (var i = 0; i < 3; i++) { var w = Main(m => { m.Saved.SetupDone = m.Draft.SetupDone = false; m.PinSet = false; }); w.Go(i); Shoot($"setup-{i + 1}", w); }
var ticket = Overlay.Picture("9:58", Exercises.All[0], "14:50", 2);
Shoot("break", new Window { Width = 1280, Height = 800, Background = Ink.Screen, Content = ticket });
Shoot("hint", new Window { SizeToContent = SizeToContent.WidthAndHeight, Background = Ink.Screen, Content = Hint.Face("Break in 5 min") });
Shoot("eye-rest", new Window { Width = 1280, Height = 800, Background = Ink.Screen, Content = Banner.Face() });
MastApp.Picture(256).Save(Path.Combine(folder, "icon.png"), new PngBitmapEncoderOptions());

static void WriteIcon(string file)
{
    var sizes = new[] { 16, 24, 32, 48, 256 };
    var pictures = sizes.Select(n => { var m = new MemoryStream(); MastApp.Picture(n).Save(m, new PngBitmapEncoderOptions()); return m.ToArray(); }).ToList();
    using var w = new BinaryWriter(File.Create(file), Encoding.ASCII);
    w.Write((short)0); w.Write((short)1); w.Write((short)sizes.Length);
    var at = 6 + 16 * sizes.Length;
    for (var i = 0; i < sizes.Length; i++)
    {
        w.Write((byte)(sizes[i] % 256)); w.Write((byte)(sizes[i] % 256)); w.Write((short)0); w.Write((short)1); w.Write((short)32);
        w.Write(pictures[i].Length); w.Write(at);
        at += pictures[i].Length;
    }
    foreach (var p in pictures) w.Write(p);
}
