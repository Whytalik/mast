// Every screen as a PNG with sample data: Render <folder>. Nothing appears on the display.
using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Media.Imaging;
using Avalonia.Threading;
using Mast.App;
using Mast.Core;

var folder = Directory.CreateDirectory(args[0]).FullName;
AppBuilder.Configure<MastApp>().UseSkia().UseHarfBuzz().UseHeadless(new AvaloniaHeadlessPlatformOptions { UseHeadlessDrawing = false }).SetupWithoutStarting();

Model Sample()
{
    var c = MastConfig.Read(File.ReadAllText(args.Length > 1 ? args[1] : "Resources/blocks.default.json"))!;
    c.SetupDone = c.Adult = true; c.AdultSites = ["example.com"];
    foreach (var g in c.Groups) g.Enabled = true;
    var m = new Model { Saved = c, Draft = c.Copy(), PinSet = true, SessionPin = "1234" };
    for (var i = 0; i < 7; i++) m.State.History[State.Key(DateTime.Now.AddDays(-i))] = 3 + i % 4;
    return m;
}

void Shoot(string name, Window w)
{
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
Shoot("settings", Main(m => m.Tab = "Settings"));
Shoot("locked", Main(m => { m.Tab = "Blocks"; m.SessionPin = null; }));
Shoot("changed", Main(m => { m.Tab = "Settings"; m.Draft.Work = 45; }));
Shoot("pin", Main(m => { m.SessionPin = null; m.Sheet = Sheet.Enter; }));
for (var i = 0; i < 3; i++) { var w = Main(m => { m.Saved.SetupDone = m.Draft.SetupDone = false; m.PinSet = false; }); w.Go(i); Shoot($"setup-{i + 1}", w); }
var ticket = Overlay.Picture("9:58", Exercises.All[0], "14:50", 2);
Shoot("break", new Window { Width = 1280, Height = 800, Background = Ink.Screen, Content = ticket });
Shoot("hint", new Window { SizeToContent = SizeToContent.WidthAndHeight, Background = Ink.Screen, Content = Hint.Face("Break in 5 min") });
MastApp.Picture(256).Save(Path.Combine(folder, "icon.png"), new PngBitmapEncoderOptions());
