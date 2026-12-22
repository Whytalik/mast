import AppKit

// State shared by all users of this Mac: countdown, break counter, free time.
final class Shared {
    let url = URL(fileURLWithPath: Paths.state)
    let dateKeys: Set<String> = ["due", "breakEnd", "chillFrom", "chillTo", "seen"]
    var dict: [String: Any] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }
    func save(_ d: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: d) else { return }
        if FileManager.default.fileExists(atPath: url.path) { try? data.write(to: url) }   // in place: the folder has the sticky bit
        else {
            FileManager.default.createFile(atPath: url.path, contents: data)
            try? FileManager.default.setAttributes([.posixPermissions: 0o666], ofItemAtPath: url.path)
        }
    }
    func object(forKey k: String) -> Any? {
        guard let v = dict[k] else { return nil }
        if dateKeys.contains(k), let t = v as? Double { return Date(timeIntervalSince1970: t) }
        return v
    }
    func string(forKey k: String) -> String? { dict[k] as? String }
    func integer(forKey k: String) -> Int { dict[k] as? Int ?? 0 }
    func set(_ v: Any?, forKey k: String) {
        var d = dict
        if let date = v as? Date { d[k] = date.timeIntervalSince1970 } else { d[k] = v }
        save(d)
    }
    func removeObject(forKey k: String) { var d = dict; d[k] = nil; save(d) }
}

// Is this session on screen (and not in the background after fast user switching)?
@MainActor func onConsole() -> Bool {
    (CGSessionCopyCurrentDictionary() as? [String: Any])?[kCGSessionOnConsoleKey as String] as? Bool ?? true
}
