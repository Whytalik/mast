import Foundation

/// Is a call going on? Seen from outside: who uses the microphone, who plays sound, is the camera on.
/// A microphone alone (a forgotten recorder) is not a call.
public struct CallTracker {
    /// Apps made for calls: their sound alone is a call, so joining muted counts.
    static let callApps = ["us.zoom", "com.microsoft.teams", "com.cisco.webex", "cisco-systems.spark", "com.apple.facetime", "com.apple.avconferenced", "com.skype", "com.google.meet"]
    /// Chats: a call needs the microphone once; muted afterwards, it goes on while there is sound.
    static let chats = ["com.tinyspeck.slackmacgap", "com.hnc.discord", "ru.keepcoder.telegram", "org.telegram", "net.whatsapp", "com.viber", "org.whispersystems.signal"]
    /// Anything else, browsers above all, may play a video after the call, so there the memory is short.
    static let memory: TimeInterval = 15 * 60

    private var app: String?
    /// Which app the call is in, as the first parts of its identifier; nil when only the camera tells.
    public private(set) var source: String?
    private var lastMic: TimeInterval = 0
    public init() {}

    /// Helpers of one app share the first three parts of the identifier.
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
