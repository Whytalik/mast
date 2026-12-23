using System.Security.Cryptography;
using System.Text;

namespace Mast.Core;

/// The PIN as the service keeps it: a PBKDF2 hash, a lock after five wrong tries, a reset that takes 24 hours.
public sealed class Pin
{
    public string Salt { get; set; } = "";
    public string Hash { get; set; } = "";
    public int Failures { get; set; }
    public long LockUntil { get; set; }
    public long? ResetAt { get; set; }
    public bool Guarded { get; set; }

    public static bool Valid(string s) => s.Length is >= 4 and <= 8 && s.All(char.IsAsciiDigit);

    static byte[] Derive(string pin, byte[] salt) => Rfc2898DeriveBytes.Pbkdf2(Encoding.UTF8.GetBytes(pin), salt, 200_000, HashAlgorithmName.SHA256, 32);

    public static Pin Create(string pin, bool guarded)
    {
        var salt = RandomNumberGenerator.GetBytes(16);
        return new Pin { Salt = Convert.ToBase64String(salt), Hash = Convert.ToBase64String(Derive(pin, salt)), Guarded = guarded };
    }

    /// Null when the PIN is right. Counts failures, so the caller must save this object afterwards.
    public string? Verify(string attempt, long now)
    {
        if (LockUntil > now) return $"Too many attempts. Try again in {(LockUntil - now) / 60 + 1} min.";
        if (Valid(attempt) && CryptographicOperations.FixedTimeEquals(Derive(attempt, Convert.FromBase64String(Salt)), Convert.FromBase64String(Hash)))
        {
            Failures = 0;
            return null;
        }
        if (++Failures < 5) return $"Wrong PIN. Attempts left: {5 - Failures}.";
        Failures = 0;
        LockUntil = now + 900;
        return "Too many attempts. Locked for 15 min.";
    }
}
