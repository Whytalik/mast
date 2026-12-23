using System.Runtime.InteropServices;
using System.Text;

namespace MastProbe;

/// The Windows functions the probe needs, and nothing else.
static class Native
{
    public const uint SuspendResume = 0x0800, QueryLimited = 0x1000, Synchronize = 0x100000;

    [DllImport("kernel32.dll", SetLastError = true)] public static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll")] public static extern bool GetProcessTimes(IntPtr h, out long created, out long exited, out long kernel, out long user);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageNameW(IntPtr h, uint flags, StringBuilder name, ref int size);
    [DllImport("kernel32.dll")] static extern bool ProcessIdToSessionId(int pid, out int session);
    // Neither is documented by Microsoft. Whether they are good enough is what the probe is here to find out.
    [DllImport("ntdll.dll")] public static extern int NtSuspendProcess(IntPtr h);
    [DllImport("ntdll.dll")] public static extern int NtResumeProcess(IntPtr h);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct ProcessEntry
    {
        public int Size; public int Usage; public int Pid; public IntPtr Heap; public int Module; public int Threads;
        public int Parent; public int Priority; public int Flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Exe;
    }
    [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr CreateToolhelp32Snapshot(uint flags, int pid);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32FirstW(IntPtr snapshot, ref ProcessEntry e);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32NextW(IntPtr snapshot, ref ProcessEntry e);

    public static List<(int Pid, int Parent, string Exe)> Processes()
    {
        var list = new List<(int, int, string)>();
        var s = CreateToolhelp32Snapshot(2, 0);
        if (s == new IntPtr(-1)) return list;
        var e = new ProcessEntry { Size = Marshal.SizeOf<ProcessEntry>() };
        for (var ok = Process32FirstW(s, ref e); ok; ok = Process32NextW(s, ref e)) list.Add((e.Pid, e.Parent, e.Exe));
        CloseHandle(s);
        return list;
    }

    public static int Session(int pid) => ProcessIdToSessionId(pid, out var s) ? s : -1;

    /// Start time and path of a process; null if it is gone or may not be looked at.
    public static (long Start, string Path)? Look(int pid)
    {
        var h = OpenProcess(QueryLimited, false, pid);
        if (h == IntPtr.Zero) return null;
        try
        {
            var b = new StringBuilder(2048);
            var n = b.Capacity;
            if (!GetProcessTimes(h, out var start, out _, out _, out _) || !QueryFullProcessImageNameW(h, 0, b, ref n)) return null;
            return (start, b.ToString());
        }
        finally { CloseHandle(h); }
    }

    public static TimeSpan Cpu(IntPtr h) => GetProcessTimes(h, out _, out _, out var k, out var u) ? TimeSpan.FromTicks(k + u) : TimeSpan.Zero;

    public delegate bool WindowProc(IntPtr w, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumWindows(WindowProc f, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr parent, WindowProc f, IntPtr p);
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr w);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr w);
    [DllImport("user32.dll")] static extern int GetWindowTextLengthW(IntPtr w);
    [DllImport("user32.dll")] static extern int GetWindowThreadProcessId(IntPtr w, out int pid);
    [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr w, int how);
    [DllImport("user32.dll")] public static extern IntPtr GetShellWindow();
    [DllImport("user32.dll")] static extern IntPtr SendMessageTimeoutW(IntPtr w, uint msg, IntPtr a, IntPtr b, uint flags, uint ms, out IntPtr result);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr w, int what, out int value, int size);

    public static int Owner(IntPtr w) { GetWindowThreadProcessId(w, out var pid); return pid; }
    public static bool Titled(IntPtr w) => GetWindowTextLengthW(w) > 0;
    public static bool Cloaked(IntPtr w) => DwmGetWindowAttribute(w, 14, out var v, 4) == 0 && v != 0;
    public static bool Answers(IntPtr w, uint ms) => SendMessageTimeoutW(w, 0, 0, 0, 0, ms, out _) != IntPtr.Zero;

    public static List<IntPtr> VisibleWindows()
    {
        var list = new List<IntPtr>();
        EnumWindows((w, _) => { if (IsWindowVisible(w)) list.Add(w); return true; }, 0);
        return list;
    }

    /// Store apps live inside a frame of ApplicationFrameHost; the app itself owns a child window.
    public static int InnerOwner(IntPtr frame)
    {
        int host = Owner(frame), found = 0;
        EnumChildWindows(frame, (w, _) => { var p = Owner(w); if (p != host) { found = p; return false; } return true; }, 0);
        return found;
    }

    // A window for the stand-in app of the self-test.
    [StructLayout(LayoutKind.Sequential)] public struct Msg { public IntPtr W; public uint M; public IntPtr A, B; public uint T; public int X, Y; public uint P; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern IntPtr CreateWindowExW(uint ex, string cls, string title, uint style, int x, int y, int w, int h, IntPtr parent, IntPtr menu, IntPtr inst, IntPtr p);
    [DllImport("user32.dll")] public static extern bool PeekMessageW(out Msg m, IntPtr w, uint a, uint b, uint remove);
    [DllImport("user32.dll")] public static extern IntPtr DispatchMessageW(ref Msg m);

    [DllImport("dnsapi.dll")] public static extern bool DnsFlushResolverCache();
}
