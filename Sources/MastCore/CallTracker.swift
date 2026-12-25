import Foundation

/// Is a call going on? Seen from outside: who uses the microphone, who plays sound, is the camera on.
/// A microphone alone (a forgotten recorder) is not a call. Apps let go of the sound for some seconds
/// in the middle of a call, so it is over only after 30 quiet seconds.
public struct CallTracker {
    static let callApps = ["us.zoom", "com.microsoft.teams", "com.cisco.webex", "cisco-systems.spark", "com.apple.facetime", "com.apple.avconferenced", "com.skype", "com.google.meet"]
    static let chats = ["com.tinyspeck.slackmacgap", "com.hnc.discord", "ru.keepcoder.telegram", "org.telegram", "net.whatsapp", "com.viber", "org.whispersystems.signal"]
    static let memory: TimeInterval = 15 * 60
    static let quiet: TimeInterval = 30

    private var app: String?
    public private(set) var source: String?
    private var lastMic: TimeInterval = 0
    private var lastCall = -TimeInterval.infinity
    public init() {}

    public static func family(_ id: String) -> String { id.lowercased().split(separator: ".").prefix(3).joined(separator: ".") }

    public mutating func update(microphone: [String], sound: [String], camera: Bool, now: TimeInterval) -> Bool {
        if heard(microphone, sound, camera, now) { lastCall = now; return true }
        if now - lastCall < Self.quiet { return true }
        app = nil; source = nil
        return false
    }

    private mutating func heard(_ microphone: [String], _ sound: [String], _ camera: Bool, _ now: TimeInterval) -> Bool {
        let mic = Set(microphone.map(Self.family)), out = Set(sound.map(Self.family))
        func listed(_ f: String, _ list: [String]) -> Bool { list.contains { f.hasPrefix($0) } }
        if let f = mic.intersection(out).sorted().first ?? mic.first(where: { listed($0, Self.callApps + Self.chats) }) { app = f; source = f; lastMic = now; return true }
        if let f = out.sorted().first(where: { listed($0, Self.callApps) }) { source = f; return true }
        if camera { source = app.flatMap { out.contains($0) ? $0 : nil }; return true }
        if let f = app, out.contains(f), listed(f, Self.chats) || now - lastMic < Self.memory { source = f; return true }
        return false
    }
}

/// The hint before a break. A break that waits for a call is not announced; after the call the hint names the time that is left.
public func breakHint(left: TimeInterval, waitsForCall: Bool) -> String? {
    waitsForCall || left <= 0 || left > 300 ? nil : "Break in \(Int((left / 60).rounded(.up))) min"
}
