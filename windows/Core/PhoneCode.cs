using System.Buffers.Binary;
using System.Security.Cryptography;

namespace Mast.Core;

/// The six digits an authenticator app shows (TOTP, RFC 6238): they reset a forgotten PIN.
public static class PhoneCode
{
    public const int Length = 20;
    const string Letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";

    /// Base32, the form authenticator apps read.
    public static string Text(byte[] secret)
    {
        var bits = string.Concat(secret.Select(b => Convert.ToString(b, 2).PadLeft(8, '0')));
        return string.Concat(bits.Chunk(5).Select(five => Letters[Convert.ToInt32(new string(five).PadRight(5, '0'), 2)]));
    }

    public static byte[]? Secret(string text)
    {
        List<byte> all = [];
        int held = 0, bits = 0;
        foreach (var c in text)
        {
            var n = Letters.IndexOf(c);
            if (n < 0) return null;
            held = (held << 5 | n) & 0xfff; bits += 5;
            if (bits >= 8) { bits -= 8; all.Add((byte)(held >> bits)); }
        }
        return all.Count == Length ? [.. all] : null;
    }

    public static string Link(byte[] secret) => $"otpauth://totp/Mast:PIN%20reset?secret={Text(secret)}&issuer=Mast";

    public static long Step(long now) => now / 30;

    public static string Code(byte[] secret, long step)
    {
        var counter = new byte[8];
        BinaryPrimitives.WriteInt64BigEndian(counter, step);
#pragma warning disable CA5350   // the standard says SHA-1, and authenticator apps know nothing else for certain
        var mac = HMACSHA1.HashData(secret, counter);
#pragma warning restore CA5350
        return ((BinaryPrimitives.ReadUInt32BigEndian(mac.AsSpan(mac[19] & 0xf)) & 0x7fffffff) % 1_000_000).ToString("D6");
    }

    /// The step the code belongs to, half a minute early or late at most. Steps up to `used` are spent: a code works once.
    public static long? Match(string code, byte[] secret, long now, long used)
    {
        for (var s = Step(now) - 1; s <= Step(now) + 1; s++) if (s > used && Code(secret, s) == code) return s;
        return null;
    }
}
