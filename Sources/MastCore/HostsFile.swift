// Text of /etc/hosts: our section between two markers, everything else untouched.
import Foundation

public enum HostsFile {
    public static let begin = "# >>> mast-blocks (managed automatically, do not edit)"
    public static let end = "# <<< mast-blocks"
    /// Safari with iCloud Private Relay does not read the hosts file. Apple names these two hosts
    /// as the way to turn Private Relay off for a network.
    public static let privateRelay = ["mask.icloud.com", "mask-h2.icloud.com"]

    public static func withoutSection(_ text: String) -> String {
        var out: [Substring] = [], skipping = false
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if !skipping, line.hasPrefix(begin) { skipping = true; continue }
            if skipping {
                if line.hasPrefix(end) { skipping = false; continue }
                if line.hasPrefix("0.0.0.0 ") || line.hasPrefix(":: ") { continue }
                skipping = false   // the end marker is gone: whatever follows is not ours
            }
            out.append(line)
        }
        while out.last == "" { out.removeLast() }
        return out.joined(separator: "\n") + "\n"
    }

    /// `domains` are blocked over IPv4 and IPv6, the long `adult` list over IPv4 only.
    public static func render(_ text: String, domains: [String], adult: [String]) -> String {
        let base = withoutSection(text)
        if domains.isEmpty && adult.isEmpty { return base }
        let own = Set(domains + privateRelay)
        let lines = own.sorted().map { "0.0.0.0 \($0)\n:: \($0)" } + adult.filter { !own.contains($0) }.map { "0.0.0.0 \($0)" }
        return base + "\n" + begin + "\n" + lines.joined(separator: "\n") + "\n" + end + "\n"
    }
}

/// Every enclosing .app of an executable, outermost first:
/// /X.app/Y.app/Contents/MacOS/y gives /X.app and /X.app/Y.app.
public func enclosingApps(_ path: String) -> [String] {
    var out: [String] = [], from = path.startIndex
    while let r = path.range(of: ".app/", range: from..<path.endIndex) {
        out.append(String(path[..<r.lowerBound]) + ".app")
        from = r.upperBound
    }
    return out
}
