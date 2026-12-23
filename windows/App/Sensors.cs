using System.Runtime.InteropServices;
using Microsoft.Win32;
using Windows.Media.Control;

namespace Mast.App;

/// What the timer needs to know about Windows. Nothing is recorded: only names of programs are read.
static partial class Sensors
{
    [StructLayout(LayoutKind.Sequential)] struct LastInput { public int Size; public uint Time; }
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LastInput i);
    [LibraryImport("kernel32.dll")] private static partial IntPtr OpenProcess(int access, [MarshalAs(UnmanagedType.Bool)] bool inherit, int pid);
    [LibraryImport("kernel32.dll")] private static partial int CloseHandle(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h, int flags, [Out] char[] name, ref int size);

    public static double Idle()
    {
        var i = new LastInput { Size = Marshal.SizeOf<LastInput>() };
        return GetLastInputInfo(ref i) ? unchecked((uint)Environment.TickCount - i.Time) / 1000.0 : 0;
    }

    static string? NameOf(int pid)
    {
        var h = OpenProcess(0x1000, false, pid);
        if (h == 0) return null;
        var buffer = new char[1024];
        var n = buffer.Length;
        try { return QueryFullProcessImageName(h, 0, buffer, ref n) ? Path.GetFileName(new string(buffer, 0, n)) : null; } finally { CloseHandle(h); }
    }

    public static bool Camera()
    {
        const string store = @"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\webcam";
        foreach (var part in new[] { "", @"\NonPackaged" })
        {
            using var k = Registry.CurrentUser.OpenSubKey(store + part);
            foreach (var name in k?.GetSubKeyNames() ?? [])
            {
                using var a = k!.OpenSubKey(name);
                if (a?.GetValue("LastUsedTimeStart") is long s && s != 0 && a.GetValue("LastUsedTimeStop") is long e && e == 0) return true;
            }
        }
        return false;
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

    /// Programs with an open sound stream, to the speakers or from the microphone.
    public static HashSet<string> Streams(bool input)
    {
        var found = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        try
        {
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
                    if (s.GetState(out var state) == 0 && state == 1 && s.IsSystemSoundsSession() != 0 && s.GetProcessId(out var pid) >= 0 && NameOf(pid) is { } name) found.Add(name);
                }
            }
        }
        catch (Exception e) when (e is COMException or InvalidCastException) { }   // no sound device, or it has just gone
        return found;
    }

    // MARK: media

    static List<GlobalSystemMediaTransportControlsSession> paused = [];

    public static async Task Pause()
    {
        try
        {
            var all = (await GlobalSystemMediaTransportControlsSessionManager.RequestAsync()).GetSessions();
            var playing = all.Where(s => s.GetPlaybackInfo()?.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing).ToList();
            var done = new List<GlobalSystemMediaTransportControlsSession>();
            foreach (var s in playing) if (await s.TryPauseAsync()) done.Add(s);
            paused = done;
        }
        catch (Exception e) when (e is COMException or InvalidOperationException) { State.Log("media: " + e.Message); }
    }

    public static async Task Resume()
    {
        var all = paused;
        paused = [];
        foreach (var s in all) try { await s.TryPlayAsync(); } catch (Exception e) when (e is COMException or InvalidOperationException) { }
    }
}
