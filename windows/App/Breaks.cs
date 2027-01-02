using Avalonia.Threading;
using Mast.Core;

namespace Mast.App;

/// The work and break timer, as in Sources/MastApp/App/AppDelegate.swift.
sealed class Breaks
{
    readonly Model model;
    readonly CallTracker calls = new();
    EyeRest eyes = new();
    bool eyesQuiet;
    readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromSeconds(1) };
    State S => model.State;
    MastConfig C => model.Saved;

    double due, lastTick;
    double? breakEnd;
    bool demo, warned, waitingCall, loaded;
    bool? wasFree;
    int postponed, ticks;
    bool looking, playing;

    public string Time = "–", Caption = "", Title = "Mast";
    public double Progress;
    public bool Call;
    public event Action? Ticked;
    public Overlay? Overlay;

    public Breaks(Model model) { this.model = model; due = Now + C.Work * 60; }

    static double Now => DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0;
    static DateTimeOffset At(double t) => DateTimeOffset.FromUnixTimeMilliseconds((long)(t * 1000)).ToLocalTime();
    double Work => C.Work * 60;
    double Rest => C.Rest * 60;
    double Away => Math.Max(Rest, 300);

    public void Start()
    {
        timer.Tick += async (_, _) => { Tick(); model.LockIfIdle(); await model.Refresh(); };
        timer.Start();
    }

    /// For the pictures: a countdown that stands still.
    public void Sample(double left) { due = Now + left; Show(Now, At(Now), false, true); }

    public List<BoardEvent> Events() => Board.Events(C, DateTimeOffset.Now,
        breakEnd != null ? null : model.OffUntil is { } off ? At(off + due - Now) : C.BreaksRun(DateTimeOffset.Now) ? At(due) : null, model.OffUntil is { } o ? At(o) : null);

    public void Take() { if (breakEnd == null) Begin(Rest); }
    public void TryEyes() { if (breakEnd == null) Banner.Say(S.EyeSeconds); }
    public void Try() { if (breakEnd == null) { demo = true; Begin(15); } }

    /// While Mast did not run the countdown stands still; after longer than a break the break has been taken.
    void Load(double now)
    {
        var away = now - S.Seen;
        if (S.BreakEnd > now) { postponed = S.Postponed; Begin(S.BreakEnd - now); }
        else if (away < Away && now - (S.Due + away) < Away) { postponed = S.Postponed; due = Math.Max(S.Due + away, now + 5); }
        else due = now + Work;
    }

    void Tick()
    {
        var now = Now;
        var local = At(now);
        TimeZoneInfo.ClearCachedData();
        if (!C.SetupDone) { Show(now, local, false, false); return; }
        if (!loaded) { loaded = true; lastTick = now; Load(now); }
        if (ticks++ % 3 == 0) Look();
        var passed = now - lastTick;
        var slept = passed >= Away;
        lastTick = now;
        if (waitingCall && !Call && breakEnd == null && now >= due) { due = now + 60; warned = true; Hint.Say("Break in 1 min"); }
        waitingCall = false;
        var free = C.IsFree(local);
        var planned = C.BreaksRun(local);
        var runs = planned && model.OffUntil == null;
        if (breakEnd is { } end)
        {
            if (now >= end)
            {
                if (!demo) { postponed = 0; S.CountBreak(); State.Log($"break finished, today: {S.Today}"); }
                Finish(demo ? null : Work);
                model.Touch();
            }
        }
        else
        {
            // Someone who watches a video does not touch the keyboard but is there.
            if (!planned || slept || (Sensors.Idle() >= Away && !playing && !Call)) { due = now + Work; postponed = 0; eyes = new(); }
            // Unblocked: the countdown stands still, or an unblock would put off every break.
            else if (!runs) { due = Math.Max(due + passed, now + 60); warned = false; }
            else
            {
                due = Math.Min(due, now + Work);
                var callWaits = S.DeferCalls && Call;
                if (now >= due) { if (callWaits) waitingCall = true; else Begin(Rest); }
                else if (!warned && S.Warn && Work > 600 && CallTracker.BreakHint(due - now, callWaits) is { } hint) { warned = true; Hint.Say(hint); }
            }
            if (due - now > 300) warned = false;
        }
        var quiet = !runs || Call;
        if (quiet && !eyesQuiet) Banner.Clear();   // only when it begins, so that "Try it" works at any time
        eyesQuiet = quiet;
        if (eyes.Due(now, S.EyeEvery * 60, S.EyeRest && runs && breakEnd == null, Call, due - now)) Banner.Say(S.EyeSeconds);
        if (wasFree == false && free && breakEnd == null) Hint.Say("Free time" + (FreeEnd(local) is { } f ? " until " + Ui.At(f) : ""));
        wasFree = free;
        Show(now, local, free, runs);
        Overlay?.Tick(Time);
        (S.Due, S.Seen, S.Postponed, S.BreakEnd) = (due, now, postponed, demo ? 0 : breakEnd ?? 0);
        if (ticks % 5 == 0) S.Save();
    }

    /// Asking Windows about sound can take a while, so it happens beside the timer.
    async void Look()
    {
        if (looking) return;
        looking = true;
        var (mic, sound, camera) = await Task.Run(() => (Sensors.Streams(true), Sensors.Streams(false), Sensors.Camera()));
        looking = false;
        playing = sound.Count > 0;
        var call = calls.Update(mic, sound, camera, (long)Now);
        if (call != Call) { Call = call; State.Log(call ? "on a call" : "call over"); }
    }

    DateTimeOffset? FreeEnd(DateTimeOffset now) =>
        Enumerable.Range(1, 1440).Select(i => now.AddSeconds(-now.Second).AddMinutes(i)).Cast<DateTimeOffset?>().FirstOrDefault(t => !C.IsFree(t!.Value));

    void Show(double now, DateTimeOffset local, bool free, bool runs)
    {
        var left = Math.Max(0, due - now);
        (Time, Caption, Title) =
            !C.SetupDone ? ("–", "not set up yet", "Mast is not set up yet")
            : breakEnd is { } end ? (Ui.Clock(end - now), "of your break left", "Break")
            : model.OffUntil is { } off ? (Ui.At(off), "is when limits are back", "Everything is open until " + Ui.At(off))
            : free ? (FreeEnd(local) is { } f ? Ui.At(f) : "Free", "is when free time ends", "Free time")
            : !runs ? ("Off", "no breaks today", "No breaks today")
            : waitingCall ? ("0:00", "waiting for your call to end", "The break waits for your call")
            : (Ui.Clock(left), "until your break", $"Break in {Math.Ceiling(left / 60)} min");
        Progress = !C.SetupDone || breakEnd == null && !runs ? 0 : Math.Clamp(breakEnd is { } e ? 1 - (e - now) / Rest : 1 - left / Work, 0, 1);
        Ticked?.Invoke();
    }

    void Begin(double seconds)
    {
        Hint.Clear();
        Banner.Clear();
        breakEnd = Now + seconds;
        State.Log(demo ? "test break" : "break started");
        if (S.PauseVideo) _ = Sensors.Pause();
        if (!demo) { S.BreakEnd = breakEnd.Value; S.Save(); }
        Overlay = new Overlay(Ui.Clock(seconds), Exercises.All[S.Exercise % Exercises.All.Length], Ui.At(At(breakEnd.Value)), demo ? 0 : 2 - postponed, Postpone);
    }

    void Postpone()
    {
        if (breakEnd == null || demo || postponed >= 2) return;
        postponed++;
        State.Log($"postponed {postponed}/2");
        Finish(300);
        Tick();
    }

    void Finish(double? next)
    {
        Overlay?.Close();
        Overlay = null;
        breakEnd = null;
        if (S.ResumeVideo) _ = Sensors.Resume();
        if (!demo) S.Exercise++;
        demo = false;
        if (next is { } n) due = Now + n;
        S.BreakEnd = 0;
        S.Save();
    }
}

static class Exercises
{
    public static readonly string[] All =
    [
        "Walk around the room and pour yourself some water.",
        "Reach up with both arms, then bend forward. 3 times.",
        "Roll your shoulders back, tilt your head side to side. 10 each.",
        "10 squats, then take a walk.",
        "Stretch your chest in a doorway, 30 seconds each side.",
        "Look far out of the window for 1 min, then take a walk.",
        "Forward lunge, 30 seconds per leg.",
    ];
}
