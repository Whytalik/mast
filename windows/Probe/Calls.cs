using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace MastProbe;

/// Who uses the microphone and the camera, and who plays sound. Nothing is recorded: only names of programs are read.
static class Calls
{
    const string Store = @"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\";

    /// Programs that Windows itself lists as using a device now.
    public static HashSet<string> InUse(string device)
    {
        var found = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var root in new[] { Registry.CurrentUser, Registry.LocalMachine })
            foreach (var part in new[] { "", @"\NonPackaged" })
            {
                using var k = root.OpenSubKey(Store + device + part);
                foreach (var name in k?.GetSubKeyNames() ?? [])
                {
                    using var a = k!.OpenSubKey(name);
                    // started, not stopped yet. A path is written with # for every \; only the file name is kept
                    if (a?.GetValue("LastUsedTimeStart") is long s && s != 0 && a.GetValue("LastUsedTimeStop") is long e && e == 0) found.Add(name.Split('#')[^1]);
                }
            }
        return found;
    }

    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class DeviceEnumerator;
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator { [PreserveSig] int EnumAudioEndpoints(int flow, int mask, out IMMDeviceCollection list); }
    [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceCollection { [PreserveSig] int GetCount(out uint n); [PreserveSig] int Item(uint i, out IMMDevice d); }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice { [PreserveSig] int Activate(ref Guid id, int context, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
    [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionManager2 { void Unused1(); void Unused2(); [PreserveSig] int GetSessionEnumerator(out IAudioSessionEnumerator list); }
    [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionEnumerator { [PreserveSig] int GetCount(out int n); [PreserveSig] int GetSession(int i, [MarshalAs(UnmanagedType.IUnknown)] out object s); }
    [ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionControl2
    {
        [PreserveSig] int GetState(out int state);
        void U1(); void U2(); void U3(); void U4(); void U5(); void U6(); void U7(); void U8(); void U9(); void U10();
        [PreserveSig] int GetProcessId(out int pid);
        [PreserveSig] int IsSystemSoundsSession();
    }
    [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioMeterInformation { [PreserveSig] int GetPeakValue(out float peak); }

    /// Programs with an open stream to a speaker (`input` false) or from a microphone, and whether anything is heard on it.
    public static Dictionary<string, bool> Streams(bool input)
    {
        var found = new Dictionary<string, bool>(StringComparer.OrdinalIgnoreCase);
        if (((IMMDeviceEnumerator)new DeviceEnumerator()).EnumAudioEndpoints(input ? 1 : 0, 1, out var devices) != 0) return found;
        devices.GetCount(out var n);
        for (uint d = 0; d < n; d++)
        {
            var id = typeof(IAudioSessionManager2).GUID;
            if (devices.Item(d, out var device) != 0 || device.Activate(ref id, 23, 0, out var m) != 0) continue;
            if (((IAudioSessionManager2)m).GetSessionEnumerator(out var sessions) != 0) continue;
            sessions.GetCount(out var count);
            for (var i = 0; i < count; i++)
            {
                if (sessions.GetSession(i, out var o) != 0) continue;
                var s = (IAudioSessionControl2)o;
                if (s.GetState(out var state) != 0 || state != 1 || s.IsSystemSoundsSession() == 0 || s.GetProcessId(out var pid) < 0) continue;
                var name = Path.GetFileName(Native.Look(pid)?.Path) ?? "?";
                var loud = ((IAudioMeterInformation)o).GetPeakValue(out var peak) == 0 && peak > 0.0001f;
                found[name] = loud || found.GetValueOrDefault(name);
            }
        }
        return found;
    }

    static void Watch(string label, int seconds)
    {
        var seen = new SortedDictionary<string, int>(StringComparer.Ordinal);
        void Count(string what) => seen[what] = seen.GetValueOrDefault(what) + 1;
        for (var i = 0; i < seconds; i++)
        {
            foreach (var a in InUse("microphone")) Count("microphone in use: " + a);
            foreach (var a in InUse("webcam")) Count("camera in use: " + a);
            foreach (var a in Streams(true).Keys) Count("microphone stream: " + a);
            foreach (var (a, loud) in Streams(false)) { Count("sound stream: " + a); if (loud) Count("sound heard: " + a); }
            Ui.Wait(1);
        }
        Ui.Report($"{label}, {seconds} looks");
        foreach (var (what, n) in seen) Ui.Report($"  {what} ({n})");
        if (seen.Count == 0) Ui.Report("  nothing");
    }

    public static void Check()
    {
        Ui.Say("""

            5. A call
            Looks at which programs use the microphone, the camera and the speakers. It records nothing and
            changes nothing, but names of programs that use them now go into the report. Close music and video first.
            You need a call with someone, or a test call: Zoom has one at zoom.us/test.
            """);
        var app = Ui.Line("Which app is the call in?");
        Ui.Report("CALL in " + string.Concat(app.Where(c => char.IsLetterOrDigit(c) || c is ' ' or '.').Take(40)));
        Ui.Enter("Do not call yet. Start?"); Watch("no call", 10);
        Ui.Enter("Join the call with the microphone on, wait until you are connected. Ready?"); Watch("in the call", 20);
        Ui.Enter("Now mute your microphone, stay in the call. Ready?"); Watch("muted", 30);
        Ui.Enter("Now leave the call. Ready?"); Watch("after the call", 10);
    }
}
