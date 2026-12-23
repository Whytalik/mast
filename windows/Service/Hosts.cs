using System.Runtime.InteropServices;
using System.Text;
using Mast.Core;

namespace Mast.Service;

sealed partial class Hosts(string path, bool real)
{
    [LibraryImport("dnsapi.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool DnsFlushResolverCache();

    /// True if the file was changed. Latin-1 keeps every byte of the rest as it is.
    public bool Apply(IReadOnlyCollection<string> domains, IReadOnlyCollection<string> adult)
    {
        var now = File.Exists(path) ? Encoding.Latin1.GetString(File.ReadAllBytes(path)) : "";
        if (now.StartsWith("\u00FF\u00FE", StringComparison.Ordinal) || now.StartsWith("\u00FE\u00FF", StringComparison.Ordinal))
            throw new InvalidDataException("the hosts file is UTF-16, Windows does not read it either");
        var next = HostsText.Render(now, domains, adult);
        if (next == now) return false;
        if (File.Exists(path) && File.GetAttributes(path) is var a && a.HasFlag(FileAttributes.ReadOnly)) File.SetAttributes(path, a & ~FileAttributes.ReadOnly);
        using (var f = new FileStream(path, FileMode.OpenOrCreate, FileAccess.Write, FileShare.Read))
        {
            f.Write(Encoding.Latin1.GetBytes(next));
            f.SetLength(f.Position);
            f.Flush(true);
        }
        if (real) DnsFlushResolverCache();
        return true;
    }
}
