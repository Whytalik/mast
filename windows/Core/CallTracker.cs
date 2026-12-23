namespace Mast.Core;

/// Is a call going on? Seen from outside, as in Sources/MastCore/CallTracker.swift: which programs use the
/// microphone, which play sound, is the camera on. A microphone alone (a forgotten recorder) is not a call.
public sealed class CallTracker
{
    static readonly HashSet<string> callApps = new(StringComparer.OrdinalIgnoreCase) { "zoom.exe", "ms-teams.exe", "teams.exe", "skype.exe", "webex.exe", "ciscocollabhost.exe" };
    static readonly HashSet<string> chats = new(StringComparer.OrdinalIgnoreCase) { "slack.exe", "discord.exe", "telegram.exe", "whatsapp.exe", "whatsapp.root.exe", "viber.exe", "signal.exe" };
    const long Memory = 15 * 60;

    string? app;
    long lastMic;

    public bool Update(IReadOnlySet<string> microphone, IReadOnlySet<string> sound, bool camera, long now)
    {
        bool Plays(string a) => sound.Contains(a, StringComparer.OrdinalIgnoreCase);
        if ((microphone.FirstOrDefault(Plays) ?? microphone.FirstOrDefault(m => callApps.Contains(m) || chats.Contains(m))) is { } talking)
        {
            app = talking; lastMic = now;
            return true;
        }
        if (sound.Any(callApps.Contains) || camera) return true;
        if (app != null && Plays(app) && (chats.Contains(app) || now - lastMic < Memory)) return true;
        app = null;
        return false;
    }
}
