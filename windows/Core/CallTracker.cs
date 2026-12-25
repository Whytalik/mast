namespace Mast.Core;

/// Is a call going on? Seen from outside, as in Sources/MastCore/CallTracker.swift: which programs use the
/// microphone, which play sound, is the camera on. A microphone alone (a forgotten recorder) is not a call.
/// It is over only after 30 quiet seconds.
public sealed class CallTracker
{
    static readonly HashSet<string> callApps = new(StringComparer.OrdinalIgnoreCase) { "zoom.exe", "ms-teams.exe", "teams.exe", "skype.exe", "webex.exe", "ciscocollabhost.exe" };
    static readonly HashSet<string> chats = new(StringComparer.OrdinalIgnoreCase) { "slack.exe", "discord.exe", "telegram.exe", "whatsapp.exe", "whatsapp.root.exe", "viber.exe", "signal.exe" };
    const long Memory = 15 * 60, Quiet = 30;

    string? app;
    long lastMic;
    long? lastCall;

    public bool Update(IReadOnlySet<string> microphone, IReadOnlySet<string> sound, bool camera, long now)
    {
        if (Heard(microphone, sound, camera, now)) { lastCall = now; return true; }
        if (now - lastCall < Quiet) return true;
        app = null;
        return false;
    }

    /// The hint before a break. A break that waits for a call is not announced; after the call the hint names the time that is left.
    public static string? BreakHint(double left, bool waitsForCall) =>
        waitsForCall || left <= 0 || left > 300 ? null : $"Break in {Math.Ceiling(left / 60)} min";

    bool Heard(IReadOnlySet<string> microphone, IReadOnlySet<string> sound, bool camera, long now)
    {
        bool Plays(string a) => sound.Contains(a, StringComparer.OrdinalIgnoreCase);
        if ((microphone.FirstOrDefault(Plays) ?? microphone.FirstOrDefault(m => callApps.Contains(m) || chats.Contains(m))) is { } talking)
        {
            app = talking; lastMic = now;
            return true;
        }
        if (sound.Any(callApps.Contains) || camera) return true;
        if (app != null && Plays(app) && (chats.Contains(app) || now - lastMic < Memory)) return true;
        return false;
    }
}
