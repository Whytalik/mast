// Mast in the notification area: the timer, the break screen, the window. One instance per user;
// Windows starts it with --background, a start by hand opens the window.
using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Media.Imaging;
using Avalonia.Styling;
using Avalonia.Themes.Fluent;
using Avalonia.Threading;

namespace Mast.App;

static class Program
{
    [STAThread]
    static int Main(string[] args)
    {
        using var single = new Mutex(true, @"Local\app.mast.Mast", out var first);
        using var open = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\app.mast.open");
        if (!first) { open.Set(); return 0; }
        AppDomain.CurrentDomain.UnhandledException += (_, e) => State.Log("stopped: " + e.ExceptionObject);
        MastApp.OpenRequest = open;
        MastApp.Background = args.Contains("--background");
        return Build().StartWithClassicDesktopLifetime(args, ShutdownMode.OnExplicitShutdown);
    }

    public static AppBuilder Build() => AppBuilder.Configure<MastApp>().UsePlatformDetect();
}

sealed class MastApp : Application
{
    public static EventWaitHandle? OpenRequest;
    public static bool Background;

    readonly Model model = new() { State = State.Load() };
    Breaks breaks = null!;
    MainWindow? window;
    TrayIcon? tray;

    public override void Initialize()
    {
        RequestedThemeVariant = ThemeVariant.Dark;
        Styles.Add(new FluentTheme());
        foreach (var state in new[] { "", "PointerOver", "Focused", "Disabled" })
        {
            Resources["TextControlBackground" + state] = Ink.Faint;
            Resources["TextControlBorderBrush" + state] = state == "Focused" ? Ink.Signal : Ink.Faint;
        }
        Name = "Mast";
    }

    public override void OnFrameworkInitializationCompleted()
    {
        base.OnFrameworkInitializationCompleted();
        if (ApplicationLifetime is not IClassicDesktopStyleApplicationLifetime) return;
        breaks = new(model);
        NativeMenuItem next = new("Mast") { IsEnabled = false }, take = new("Take a break now"), off = new("Unblock 1 h"), show = new("Open Mast");
        take.Click += (_, _) => breaks.Take();
        show.Click += (_, _) => Open();
        off.Click += (_, _) => { if (off.Header == "Block again") _ = model.BlockAgain(); else _ = model.Disable(); };
        tray = new TrayIcon { Icon = Icon(32), ToolTipText = "Mast", IsVisible = true, Menu = new NativeMenu { next, new NativeMenuItemSeparator(), take, off, show } };
        tray.Clicked += (_, _) => Open();
        breaks.Ticked += () =>
        {
            if (tray.ToolTipText != breaks.Title) { tray.ToolTipText = next.Header = breaks.Title; }
            var name = model.OffUntil != null ? "Block again" : $"Unblock 1 h ({model.UnblocksLeft} left)";
            if (off.Header != name) off.Header = name;
            var ready = model.Saved.SetupDone && (model.OffUntil != null || model.UnblocksLeft > 0);
            if (off.IsEnabled != ready) off.IsEnabled = ready;
            var shown = model.OffUntil != null || !model.Locked;
            if (off.IsVisible != shown) off.IsVisible = shown;
        };
        new Thread(() => { while (OpenRequest!.WaitOne()) Dispatcher.UIThread.Post(Open); }) { IsBackground = true }.Start();
        Begin();
    }

    async void Begin()
    {
        for (var i = 0; i < 20; i++)   // at sign-in the service may still be starting
        {
            await model.Refresh();
            if (model.Heard) break;
            await Task.Delay(500);
        }
        breaks.Start();
        State.Log("started");
        if (!Background || !model.Saved.SetupDone) Open();
    }

    void Open()
    {
        if (window == null)
        {
            window = new MainWindow(model, breaks) { Icon = Icon(256) };
            window.Closed += (_, _) => window = null;
            window.Show();
        }
        if (window.WindowState == WindowState.Minimized) window.WindowState = WindowState.Normal;
        window.Activate();
        if (model.Sheet != Sheet.None) model.Touch();
    }

    public static WindowIcon Icon(int size) => new(Picture(size));

    public static RenderTargetBitmap Picture(int size)
    {
        var b = new RenderTargetBitmap(new(size, size));
        using var c = b.CreateDrawingContext();
        c.DrawRectangle(Ink.Ground, null, new Rect(0, 0, size, size), size * 0.2, size * 0.2);
        Mark.Draw(c, new Rect(size * 0.22, size * 0.17, size * 0.56, size * 0.66));
        return b;
    }
}
