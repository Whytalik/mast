using System.Text;

namespace Mast.Core;

/// The section of Mast in the hosts file of Windows. The text around it is never rewritten, to the byte.
public static class HostsText
{
    public const string Begin = "# >>> mast-blocks (managed automatically, do not edit)", End = "# <<< mast-blocks";
    const string NL = "\r\n";

    static (int From, int To)? Find(string text)
    {
        var at = text.StartsWith(Begin, StringComparison.Ordinal) ? 0 : text.IndexOf("\n" + Begin, StringComparison.Ordinal) + 1;
        if (at == 0 && !text.StartsWith(Begin, StringComparison.Ordinal)) return null;
        var from = at;
        if (from > 0 && text[from - 1] == '\n') from--;
        if (from > 0 && text[from - 1] == '\r') from--;
        var whole = false;
        var to = Next(text, at);
        while (to < text.Length)
        {
            bool Is(string s) => string.CompareOrdinal(text, to, s, 0, s.Length) == 0;
            if (Is(End)) { to = Next(text, to); whole = true; break; }
            if (!Is("0.0.0.0 ") && !Is(":: ")) break;   // the end marker is lost: what follows is not ours
            to = Next(text, to);
        }
        return (whole ? from : at, to);
    }

    static int Next(string text, int i) { var n = text.IndexOf('\n', i); return n < 0 ? text.Length : n + 1; }

    public static string Without(string text)
    {
        while (Find(text) is var (from, to)) text = text.Remove(from, to - from);
        return text;
    }

    public static string Render(string text, IReadOnlyCollection<string> domains, IReadOnlyCollection<string> adult)
    {
        var plain = Without(text);
        if (domains.Count + adult.Count == 0) return plain;
        var b = new StringBuilder(plain).Append(NL).Append(Begin).Append(NL);
        foreach (var d in domains) b.Append("0.0.0.0 ").Append(d).Append(NL).Append(":: ").Append(d).Append(NL);
        var own = domains.ToHashSet();
        foreach (var d in adult) if (!own.Contains(d)) b.Append("0.0.0.0 ").Append(d).Append(NL);
        return b.Append(End).Append(NL).ToString();
    }
}
