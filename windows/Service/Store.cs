using System.Security.AccessControl;
using System.Security.Principal;
using System.Text.Json;
using Mast.Core;

namespace Mast.Service;

/// The files of the service, in a folder that only the system and administrators can open.
sealed class Store(string folder)
{
    string At(string name) => Path.Combine(folder, name);

    public static void Prepare(string folder, bool trial)
    {
        if (trial) { Directory.CreateDirectory(folder); return; }
        var rules = new DirectorySecurity();
        rules.SetAccessRuleProtection(true, false);
        rules.SetOwner(new SecurityIdentifier(WellKnownSidType.BuiltinAdministratorsSid, null));
        foreach (var who in new[] { WellKnownSidType.LocalSystemSid, WellKnownSidType.BuiltinAdministratorsSid })
            rules.AddAccessRule(new(new SecurityIdentifier(who, null), FileSystemRights.FullControl,
                InheritanceFlags.ContainerInherit | InheritanceFlags.ObjectInherit, PropagationFlags.None, AccessControlType.Allow));
        // Anyone may create folders in ProgramData, so one that is there already may be somebody else's.
        var d = new DirectoryInfo(folder);
        if (d.Exists && d.GetAccessControl().GetOwner(typeof(SecurityIdentifier)) is SecurityIdentifier o
            && !o.IsWellKnown(WellKnownSidType.LocalSystemSid) && !o.IsWellKnown(WellKnownSidType.BuiltinAdministratorsSid))
            d.MoveTo(folder + ".old-" + Guid.NewGuid().ToString("N"));
        d = new DirectoryInfo(folder);
        if (d.Exists) d.SetAccessControl(rules); else d.Create(rules);
    }

    string? Text(string name) { try { return File.ReadAllText(At(name)); } catch (IOException) { return null; } }

    void Write(string name, string text)
    {
        File.WriteAllText(At(name + ".new"), text);
        File.Move(At(name + ".new"), At(name), true);
    }

    T? Load<T>(string name) where T : class
    {
        try { return Text(name) is { } t ? JsonSerializer.Deserialize<T>(t) : null; } catch (JsonException) { return null; }
    }

    void Save<T>(string name, T? value) where T : class { if (value == null) File.Delete(At(name)); else Write(name, JsonSerializer.Serialize(value)); }

    /// Damaged settings are replaced by the last good ones.
    public MastConfig Config
    {
        get => MastConfig.Read(Text("blocks.json")) ?? MastConfig.Read(Text("blocks.backup.json"))
            ?? MastConfig.Read(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "blocks.default.json")))!;
        set { var t = value.Encoded(); Write("blocks.json", t); Write("blocks.backup.json", t); }
    }

    public Pin? Pin { get => Load<Pin>("pin.json"); set => Save("pin.json", value); }
    public Pauses Pauses
    {
        get
        {
            // A file held by another program must not look like a new one: that would give back everything used.
            for (var i = 0; i < 50 && File.Exists(At("off.json")); i++)
            {
                try { return JsonSerializer.Deserialize<Pauses>(File.ReadAllText(At("off.json"))) ?? new(); }
                catch (JsonException) { return new(); }
                catch (IOException) { Thread.Sleep(100); }
            }
            return new();
        }
        set => Save("off.json", value);
    }
    public List<string> DnsKeys { get => Load<List<string>>("dns-keys.json") ?? []; set => Save("dns-keys.json", value); }

    public void Log(string line)
    {
        try
        {
            var f = new FileInfo(At("service.log"));
            if (f.Exists && f.Length > 500_000) f.MoveTo(At("service.old.log"), true);
            File.AppendAllText(At("service.log"), $"{DateTime.Now:yyyy-MM-dd HH:mm:ss} {line}\r\n");
        }
        catch (IOException) { }
    }
}
