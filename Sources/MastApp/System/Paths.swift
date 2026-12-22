import Foundation

/// Where the daemon and the app meet. `--sandbox <folder>` moves everything into one folder, for trying the app without touching real files.
enum Paths {
    static let sandbox: String? = {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--sandbox"), i + 1 < a.count else { return nil }
        return a[i + 1]
    }()
    static let support = sandbox ?? "/Library/Application Support/Mast"
    private static let common = sandbox ?? "/Users/Shared"
    static let config = support + "/blocks.json"
    static let status = support + "/status.json"
    static let night = support + "/night.json"
    static let request = common + "/mast-request.json"
    static let result = common + "/mast-result.json"
    static let state = common + "/mast-state.json"
    static let log = (sandbox ?? NSHomeDirectory() + "/Library/Logs") + "/Mast.log"
}

func log(_ text: String) {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    let line = f.string(from: Date()) + " " + text
    print(line)
    fflush(stdout)
    if !FileManager.default.fileExists(atPath: Paths.log) { FileManager.default.createFile(atPath: Paths.log, contents: nil) }
    guard let h = FileHandle(forWritingAtPath: Paths.log) else { return }
    h.seekToEndOfFile(); h.write(Data((line + "\n").utf8)); try? h.close()
}

func readObject(_ path: String) -> [String: Any] {
    guard let d = FileManager.default.contents(atPath: path) else { return [:] }
    return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
}
