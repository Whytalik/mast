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
    public string? Phone { get; set; }
    public long PhoneStep { get; set; }
    public int PhoneFailures { get; set; }
    public long PhoneLockUntil { get; set; }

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
        var (failures, until) = (Failures, LockUntil);
        var error = Try("PIN", now, ref failures, ref until, () => Valid(attempt) && CryptographicOperations.FixedTimeEquals(Derive(attempt, Convert.FromBase64String(Salt)), Convert.FromBase64String(Hash)));
        (Failures, LockUntil) = (failures, until);
        return error;
    }

    /// The same for a code from the paired phone. It counts apart: whoever forgot the PIN has just used up its attempts.
    public string? VerifyPhone(string code, long now)
    {
        if (Phone == null || PhoneCode.Secret(Phone) is not { } secret) return "No phone is paired.";
        var (failures, until) = (PhoneFailures, PhoneLockUntil);
        long? step = null;
        var error = Try("code", now, ref failures, ref until, () => (step = PhoneCode.Match(code, secret, now, PhoneStep)) != null);
        (PhoneFailures, PhoneLockUntil, PhoneStep) = (failures, until, step ?? PhoneStep);
        return error;
    }

    static string? Try(string what, long now, ref int failures, ref long until, Func<bool> right)
    {
        if (until > now) return $"Too many attempts. Try again in {(until - now) / 60 + 1} min.";
        if (right()) { failures = 0; return null; }
        if (++failures < 5) return $"Wrong {what}. Attempts left: {5 - failures}.";
        (failures, until) = (0, now + 900);
        return "Too many attempts. Locked for 15 min.";
    }

    public string? Pair(string text, string code, long now)
    {
        if (PhoneCode.Secret(text) is not { } secret || PhoneCode.Match(code, secret, now, 0) is not { } step) return "Wrong code. Type the one the phone shows now.";
        (Phone, PhoneStep, PhoneFailures, PhoneLockUntil, ResetAt) = (text, step, 0, 0, null);
        return null;
    }
}
