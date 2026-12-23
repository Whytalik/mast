import Foundation

/// Sends a request to the root daemon and waits for its answer. The daemon checks the PIN and writes the settings.
enum DaemonClient {
    /// Leaves a message without waiting: during shutdown there is no time for an answer.
    static func tell(_ op: String) {
        guard let d = try? JSONSerialization.data(withJSONObject: ["id": UUID().uuidString, "op": op]) else { return }
        post(d)
    }

    /// The daemon takes a request the moment it appears, so the file gets its name only when it is complete.
    private static func post(_ data: Data) {
        let new = Paths.request + "." + UUID().uuidString
        try? FileManager.default.removeItem(atPath: Paths.request)
        guard FileManager.default.createFile(atPath: new, contents: data, attributes: [.posixPermissions: 0o600]) else { return }
        if rename(new, Paths.request) != 0 { unlink(new) }
    }

    /// Resets the PIN with an administrator password, asked for by macOS itself. nil when it worked.
    static func resetAsAdministrator() async -> String? {
        guard Paths.sandbox == nil else { return "Not available in a trial run." }
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "do shell script \"'/Library/Application Support/Mast/blockd' --reset-pin\" with prompt \"Mast: reset the PIN\" with administrator privileges"]
        p.standardError = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice
        return await withCheckedContinuation { c in
            p.terminationHandler = { c.resume(returning: $0.terminationStatus == 0 ? nil : "The PIN was not reset.") }
            do { try p.run() } catch { p.terminationHandler = nil; c.resume(returning: "The PIN was not reset.") }
        }
    }

    /// nil when it worked, otherwise the text to show.
    @MainActor static func send(_ op: String, _ body: [String: Any] = [:]) async -> String? {
        let id = UUID().uuidString
        var r = body; r["id"] = id; r["op"] = op
        guard let data = try? JSONSerialization.data(withJSONObject: r) else { return "Request failed." }
        post(data)
        for _ in 0..<200 {
            try? await Task.sleep(for: .milliseconds(100))
            let o = readObject(Paths.result)
            if o["id"] as? String == id { return o["ok"] as? Bool == true ? nil : (o["error"] as? String ?? "Request failed.") }
        }
        try? FileManager.default.removeItem(atPath: Paths.request)
        return "The Mast service did not answer. Run mast-setup install again."
    }
}
