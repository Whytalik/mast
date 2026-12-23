using Microsoft.Win32;

namespace Mast.Service;

/// Rules for browsers: DNS over HTTPS off, because it goes around the hosts file, and sites that never open
/// closed with all their subdomains. Entries of Mast have numbers from 70001, so those of an administrator stay.
sealed class Policies(RegistryKey root, string at, Store store)
{
    const int First = 70001;
    static readonly string[] chromium = [@"Google\Chrome", @"Microsoft\Edge", @"BraveSoftware\Brave", "Vivaldi", "Chromium"];

    public void Apply(IReadOnlyList<string> sites, IReadOnlyList<string> popular)
    {
        foreach (var b in chromium)
        {
            Dns(b, "DnsOverHttpsMode", "off");
            List(b + @"\URLBlocklist", [.. sites.Concat(popular).Distinct()]);
        }
        Dns(@"Mozilla\Firefox\DNSOverHTTPS", "Enabled", 0);
        Dns(@"Mozilla\Firefox\DNSOverHTTPS", "Locked", 1);
        List(@"Mozilla\Firefox\WebsiteFilter\Block", [.. popular.Select(s => $"*://*.{s}/*")]);   // read only when Firefox starts
    }

    void Dns(string key, string name, object value)
    {
        using var k = root.CreateSubKey(at + @"\" + key);
        if (k.GetValue(name) != null) return;
        var id = key + "|" + name;
        if (store.DnsKeys is var mine && !mine.Contains(id)) store.DnsKeys = [.. mine, id];
        k.SetValue(name, value);
    }

    static IEnumerable<string> Ours(RegistryKey k) => k.GetValueNames().Where(n => int.TryParse(n, out var i) && i >= First);

    void List(string key, List<string> values)
    {
        using (var k = root.OpenSubKey(at + @"\" + key))
            if (values.Count == 0 ? k == null || !Ours(k).Any() : k != null && Ours(k).Order().Select(n => k.GetValue(n) as string).SequenceEqual(values)) return;
        using (var k = root.CreateSubKey(at + @"\" + key))
        {
            foreach (var n in Ours(k).ToList()) k.DeleteValue(n);
            for (var i = 0; i < values.Count; i++) k.SetValue((First + i).ToString(), values[i]);
        }
        if (values.Count == 0) Tidy(key);
    }

    public void Remove()
    {
        foreach (var b in chromium) List(b + @"\URLBlocklist", []);
        List(@"Mozilla\Firefox\WebsiteFilter\Block", []);
        foreach (var id in store.DnsKeys)
        {
            var p = id.Split('|');
            using (var k = root.OpenSubKey(at + @"\" + p[0], true)) k?.DeleteValue(p[1], false);
            Tidy(p[0]);
        }
        store.DnsKeys = [];
    }

    /// Takes out keys that hold nothing, up to the key all rules live under.
    void Tidy(string key)
    {
        for (; key != ""; key = key.Contains('\\') ? key[..key.LastIndexOf('\\')] : "")
        {
            using (var k = root.OpenSubKey(at + @"\" + key)) if (k != null && k.SubKeyCount + k.ValueCount > 0) return;
            root.DeleteSubKey(at + @"\" + key, false);
        }
    }
}
