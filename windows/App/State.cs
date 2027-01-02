using System.Text.Json;

namespace Mast.App;

/// What belongs to this user alone: the countdown, the breaks taken, and choices that need no PIN.
sealed class State
{
    public double Due { get; set; }
    public double BreakEnd { get; set; }
    public double Seen { get; set; }
    public int Postponed { get; set; }
    public int Exercise { get; set; }
    public Dictionary<string, int> History { get; set; } = [];
    public bool PauseVideo { get; set; } = true;
    public bool ResumeVideo { get; set; } = true;
    public bool DeferCalls { get; set; } = true;
    public bool Warn { get; set; } = true;
    public bool EyeRest { get; set; }
    public int EyeEvery { get; set; } = 20;
    public int EyeSeconds { get; set; } = 20;
    public bool PinExpected { get; set; }

    public static readonly string Folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Mast");
    static string File => Path.Combine(Folder, "state.json");
    bool kept;

    public static string Key(DateTime d) => d.ToString("yyyy-MM-dd");
    public int Today => History.GetValueOrDefault(Key(DateTime.Now));

    public static State Load()
    {
        State s;
        try { s = JsonSerializer.Deserialize<State>(System.IO.File.ReadAllText(File)) ?? new(); }
        catch (Exception e) when (e is IOException or JsonException or UnauthorizedAccessException) { s = new(); }
        s.History ??= [];
        s.kept = true;
        return s;
    }

    public void Save()
    {
        if (!kept) return;   // sample data of the pictures
        try
        {
            Directory.CreateDirectory(Folder);
            System.IO.File.WriteAllText(File + ".new", JsonSerializer.Serialize(this));
            System.IO.File.Move(File + ".new", File, true);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }

    public void CountBreak()
    {
        History[Key(DateTime.Now)] = Today + 1;
        History = History.OrderByDescending(h => h.Key).Take(60).ToDictionary();
    }

    public static void Log(string line)
    {
        try
        {
            Directory.CreateDirectory(Folder);
            var f = new FileInfo(Path.Combine(Folder, "Mast.log"));
            if (f.Exists && f.Length > 500_000) f.MoveTo(Path.Combine(Folder, "Mast.old.log"), true);
            System.IO.File.AppendAllText(Path.Combine(Folder, "Mast.log"), $"{DateTime.Now:yyyy-MM-dd HH:mm:ss} {line}\r\n");
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
    }
}
