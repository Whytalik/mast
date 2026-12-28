import CryptoKit
import Foundation

/// The six digits an authenticator app shows (TOTP, RFC 6238): they reset a forgotten PIN.
public enum PhoneCode {
    public static let length = 20
    private static let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

    /// Base32, the form authenticator apps read.
    public static func text(_ secret: Data) -> String {
        let bits = secret.map { b in String(repeating: "0", count: b.leadingZeroBitCount) + (b == 0 ? "" : String(b, radix: 2)) }.joined()
        return stride(from: 0, to: bits.count, by: 5).map { i in
            let five = bits.dropFirst(i).prefix(5)
            return String(letters[Int(five + String(repeating: "0", count: 5 - five.count), radix: 2)!])
        }.joined()
    }

    public static func secret(_ text: String) -> Data? {
        var out = Data(), held = 0, bits = 0
        for c in text {
            guard let n = letters.firstIndex(of: c) else { return nil }
            held = (held << 5 | n) & 0xfff; bits += 5
            if bits >= 8 { bits -= 8; out.append(UInt8(held >> bits & 0xff)) }
        }
        return out.count == length ? out : nil
    }

    public static func link(_ secret: Data) -> String { "otpauth://totp/Mast:PIN%20reset?secret=\(text(secret))&issuer=Mast" }

    public static func step(at now: Date) -> Int { Int(now.timeIntervalSince1970 / 30) }

    public static func code(_ secret: Data, step: Int) -> String {
        let mac = Array(HMAC<Insecure.SHA1>.authenticationCode(for: withUnsafeBytes(of: UInt64(step).bigEndian) { Data($0) }, using: SymmetricKey(data: secret)))
        let at = Int(mac[19] & 0xf), n = mac[at..<at + 4].reduce(0) { $0 << 8 | Int($1) } & 0x7fff_ffff
        return String(format: "%06d", n % 1_000_000)
    }

    /// The step the code belongs to, half a minute early or late at most. Steps up to `used` are spent: a code works once.
    public static func match(_ code: String, _ secret: Data, at now: Date, used: Int) -> Int? {
        let s = step(at: now)
        return (s - 1...s + 1).first { $0 > used && self.code(secret, step: $0) == code }
    }
}
