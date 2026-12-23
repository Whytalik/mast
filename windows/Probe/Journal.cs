using System.Text.Json;

namespace MastProbe;

/// The start time tells a process from a later one with the same number.
record Proc(int Pid, long Start);
record Win(long Handle, int Pid);
record SleepEntry(string Id, List<Proc> Procs, List<Win> Windows);
record PolicyEntry(List<string> Browsers, List<string> Created);

/// What has been changed, written down before it is done, so that `undo` works after a crash or a restart too.
/// The file is only a reminder: undo removes nothing but what the probe itself could have put there.
static class Journal
{
    public static readonly string Dir = Environment.GetEnvironmentVariable("MAST_PROBE_DIR")
        ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MastProbe");
    static string File_(string name) => Path.Combine(Dir, name + ".json");

    public static void Write<T>(string name, T entry)
    {
        Directory.CreateDirectory(Dir);
        var t = File_(name) + ".new";
        using (var f = new FileStream(t, FileMode.Create)) { JsonSerializer.Serialize(f, entry); f.Flush(true); }
        File.Move(t, File_(name), true);
    }

    public static T? Read<T>(string name) where T : class
    {
        try { return JsonSerializer.Deserialize<T>(File.ReadAllBytes(File_(name))); }
        catch (Exception e) when (e is IOException or JsonException or UnauthorizedAccessException) { return null; }
    }

    public static bool Has(string name) => File.Exists(File_(name));
    public static void Remove(string name) => File.Delete(File_(name));

    /// Exactly one caller gets the entry. An app must be woken once: a second time could start a thread it holds back itself.
    public static T? Claim<T>(string name) where T : class
    {
        var mine = File_(name) + "." + Environment.ProcessId;
        try { File.Move(File_(name), mine, true); } catch (IOException) { return null; }
        try { return JsonSerializer.Deserialize<T>(File.ReadAllBytes(mine)); }
        catch (JsonException) { return null; }
        finally { File.Delete(mine); }
    }

    public static bool Pending => Has("sleep") || Has("hosts") || Has("policies");
}
