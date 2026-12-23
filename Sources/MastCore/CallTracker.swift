import Foundation

/// Is a call going on? Seen from outside: who uses the microphone, who plays sound, is the camera on.
/// A microphone alone (a forgotten recorder) is not a call.
public struct CallTracker {
    static let callApps = ["us.zoom", "com.microsoft.teams", "com.cisco.webex", "cisco-systems.spark", "com.apple.facetime", "com.apple.avconferenced", "com.skype", "com.google.meet"]
    static let chats = ["com.tinyspeck.slackmacgap", "com.hnc.discord", "ru.keepcoder.telegram", "org.telegram", "net.whatsapp", "com.viber", "org.whispersystems.signal"]
    static let memory: TimeInterval = 15 * 60

    private var app: String?
    public private(set) var source: String?
    private var lastMic: TimeInterval = 0
    public init() {}

    public static func family(_ id: String) -> String { id.lowercased().split(separator: ".").prefix(3).joined(separator: ".") }

    public mutating func update(microphone: [String], sound: [String], camera: Bool, now: TimeInterval) -> Bool {
        let mic = Set(microphone.map(Self.family)), out = Set(sound.map(Self.family))
        func listed(_ f: String, _ list: [String]) -> Bool { list.contains { f.hasPrefix($0) } }
        if let f = mic.intersection(out).sorted().first ?? mic.first(where: { listed($0, Self.callApps + Self.chats) }) { app = f; source = f; lastMic = now; return true }
        if let f = out.sorted().first(where: { listed($0, Self.callApps) }) { source = f; return true }
        if camera { source = app.flatMap { out.contains($0) ? $0 : nil }; return true }
        if let f = app, out.contains(f), listed(f, Self.chats) || now - lastMic < Self.memory { source = f; return true }
        app = nil; source = nil
        return false
    }
}
