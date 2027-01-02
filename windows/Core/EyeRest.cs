namespace Mast.Core;

/// When to remind someone to rest their eyes, as in Sources/MastCore/EyeRest.swift.
public sealed class EyeRest(double? since = null)
{
    const double NearBreak = 270;   // not 300: work and eye rest go in steps of 5 minutes, and a tick is never exactly on time
    double? since = since;

    /// "runs" is false when nothing should remind now; the time then starts again. "waits" only holds the reminder back.
    public bool Due(double now, double every, bool runs, bool waits, double breakIn)
    {
        if (!runs) { since = null; return false; }
        if (since is not { } s || s > now) { since = now; return false; }
        if (now - s < every || waits || breakIn < NearBreak) return false;
        since = now;
        return true;
    }
}
