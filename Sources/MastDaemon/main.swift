// Scheduled site blocker + PIN-protected settings. Runs as root (launchd daemon).
import Foundation
import MastCore
import CommonCrypto

let args = CommandLine.arguments
func option(_ name: String, _ fallback: String) -> String {
    if let i = args.firstIndex(of: name), i + 1 < args.count { return args[i + 1] }
    return fallback
}
let dir = option("--dir", "/Library/Application Support/Mast")
let configPath = dir + "/blocks.json"
let pinPath = dir + "/pin.json"
let statusPath = dir + "/status.json"
let adultPath = dir + "/adult.txt"
let hostsPath = option("--hosts", "/etc/hosts")
let policyDir = option("--policy-dir", "/Library/Managed Preferences")
let nightGrace = Double(option("--grace", "60")) ?? 60
let offTime = Double(option("--off-time", "3600")) ?? 3600
let requestPath = option("--request", "/Users/Shared/mast-request.json")
let resultPath = option("--result", "/Users/Shared/mast-result.json")
let dry = args.contains("--dry")
let day: TimeInterval = 24 * 3600

// MARK: PIN

func readConfig() -> MastConfig? { MastConfig.read(FileManager.default.contents(atPath: configPath)) }

func guardConfig() {
    let fm = FileManager.default, copy = dir + "/blocks.backup.json"
    let now = fm.contents(atPath: configPath), kept = fm.contents(atPath: copy)
    if MastConfig.read(now) != nil { if now != kept { try? now!.write(to: URL(fileURLWithPath: copy), options: .atomic) }; return }
    guard MastConfig.read(kept) != nil, (try? kept!.write(to: URL(fileURLWithPath: configPath), options: .atomic)) != nil else { return }
    try? fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: configPath)
    print("settings were damaged, the last good ones are back")
}

func readJSON(_ path: String) -> [String: Any]? {
    guard let d = FileManager.default.contents(atPath: path) else { return nil }
    return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
}
func writeJSON(_ obj: [String: Any], _ path: String, mode: Int) {
    guard let d = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]) else { return }
    // The mode is set before the file gets its name: the app must never meet one it may not read yet.
    let new = path + "." + UUID().uuidString
    let fd = open(new, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
    guard fd >= 0 else { return }
    let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    guard (try? handle.write(contentsOf: d)) != nil, fchmod(fd, mode_t(mode)) == 0, rename(new, path) == 0 else { unlink(new); return }
}

func hashPin(_ pin: String, _ salt: Data) -> String {
    var out = [UInt8](repeating: 0, count: 32)
    let pass = Array(pin.utf8)
    _ = salt.withUnsafeBytes { s in
        CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pass.map { Int8(bitPattern: $0) }, pass.count,
                             s.bindMemory(to: UInt8.self).baseAddress, salt.count,
                             CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 200_000, &out, out.count)
    }
    return out.map { String(format: "%02x", $0) }.joined()
}
func validPin(_ s: String) -> Bool { s.range(of: #"^\d{4,8}$"#, options: .regularExpression) != nil }

var pin: [String: Any]? = readJSON(pinPath)

/// Five mistakes lock for 15 minutes. The PIN and the phone's code count apart: whoever forgot the PIN has just used up its attempts.
func attempt(_ what: String, _ failures: String, _ lock: String, _ right: ([String: Any]) -> Bool) -> String? {
    guard var p = pin else { return nil }
    defer { pin = p; writeJSON(p, pinPath, mode: 0o600) }
    let now = Date().timeIntervalSince1970
    if let until = p[lock] as? Double, until > now { return "Too many attempts. Try again in \(Int((until - now) / 60) + 1) min." }
    if right(p) { p[failures] = 0; return nil }
    let fails = (p[failures] as? Int ?? 0) + 1
    if fails >= 5 { p[failures] = 0; p[lock] = now + 900 } else { p[failures] = fails }
    return fails >= 5 ? "Too many attempts. Locked for 15 min." : "Wrong \(what). Attempts left: \(5 - fails)."
}

func verify(_ given: String) -> String? {
    attempt("PIN", "failures", "lockUntil") { p in
        validPin(given) && hashPin(given, Data(base64Encoded: p["salt"] as? String ?? "") ?? Data()) == (p["hash"] as? String ?? "")
    }
}

func setPin(_ new: String, guarded: Bool? = nil) -> String? {
    guard validPin(new) else { return "PIN must be 4 to 8 digits." }
    var salt = Data(count: 16)
    _ = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
    var p: [String: Any] = ["salt": salt.base64EncodedString(), "hash": hashPin(new, salt), "failures": 0,
                            "guarded": guarded ?? pin?["guarded"] as? Bool ?? false]
    p["phone"] = pin?["phone"]; p["phoneStep"] = pin?["phoneStep"]
    pin = p; writeJSON(p, pinPath, mode: 0o600); allowed = nil
    return nil
}

/// A right code from the paired phone allows one new PIN within 5 minutes, to whoever knows that code.
var allowed: (code: String, until: Double)?

func checkPhone(_ code: String) -> String? {
    guard let secret = (pin?["phone"] as? String).flatMap(PhoneCode.secret) else { return "No phone is paired." }
    let now = Date()
    var step: Int?
    if let e = attempt("code", "phoneFailures", "phoneLockUntil", { p in
        step = PhoneCode.match(code, secret, at: now, used: p["phoneStep"] as? Int ?? 0); return step != nil
    }) { return e }
    pin?["phoneStep"] = step; writeJSON(pin!, pinPath, mode: 0o600)
    allowed = (code, now.timeIntervalSince1970 + 300)
    return nil
}

// MARK: blocking turned off for an hour or a day

let offPath = dir + "/off.json"
var pauses = FileManager.default.contents(atPath: offPath).flatMap { try? JSONDecoder().decode(Pauses.self, from: $0) } ?? Pauses()
func blockingOff(at now: Double) -> Bool { pauses.active(at: Date(timeIntervalSince1970: now)) }
func changePauses(_ change: (inout Pauses) -> String?) -> String? {
    let before = pauses, error = change(&pauses)
    if pauses != before, let d = try? JSONEncoder().encode(pauses), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] { writeJSON(o, offPath, mode: 0o600) }
    return error
}

// The request lies in a folder anyone can write to. Links are not followed, a pipe cannot make us wait,
// and only a regular file of sensible size is read. Returns nil if there is no request at all.
func takeRequest() -> [String: Any]? {
    var info = stat()
    guard lstat(requestPath, &info) == 0 else { return nil }
    guard info.st_mode & S_IFMT == S_IFREG else {
        if unlink(requestPath) != 0 { rename(requestPath, requestPath + ".junk-" + UUID().uuidString) }
        return [:]
    }
    let fd = open(requestPath, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
    defer { unlink(requestPath) }
    guard fd >= 0 else { return [:] }
    let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size < 1_000_000,
          let data = try? handle.read(upToCount: 1_000_000) else { return [:] }
    return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
}

func handle(_ req: [String: Any]) {
    let fm = FileManager.default
    guard let id = req["id"] as? String else { return }
    pin = readJSON(pinPath)
    let op = req["op"] as? String ?? ""
    let given = req["pin"] as? String ?? ""
    func reply(_ error: String?) { writeJSON(["id": id, "ok": error == nil, "error": error ?? ""], resultPath, mode: 0o644) }
    let now = Date().timeIntervalSince1970

    switch op {
    case "forgot":
        if pin?["phone"] != nil { return reply("This PIN is reset with a code from the paired phone.") }
        if pin?["guarded"] as? Bool == true { return reply("Only an administrator can reset this PIN.") }
        if var p = pin, p["resetAt"] == nil { p["resetAt"] = now + day; pin = p; writeJSON(p, pinPath, mode: 0o600) }
        reply(nil)
    case "cancelReset":
        if var p = pin { p["resetAt"] = nil; pin = p; writeJSON(p, pinPath, mode: 0o600) }
        reply(nil)
    case "nightExtend":
        guard !blockingOff(at: now), nightState?.postpone(at: now) == true else { return reply("Postponing is not available.") }
        saveNight()
        publishNight()
        reply(nil)
    case "disable":
        if let e = verify(given) ?? changePauses({ $0.start(at: Date(), length: offTime) }) { return reply(e) }
        publishNight()
        reply(nil)
    case "dayOff":
        if let e = verify(given) ?? changePauses({ $0.startDayOff(at: Date()) }) { return reply(e) }
        publishNight()
        reply(nil)
    case "enable":   // stricter, so no PIN
        if let e = changePauses({ $0.end(at: Date()) }) { return reply(e) }
        nightState?.resume(at: now, grace: nightGrace); saveNight()
        publishNight()
        reply(nil)
    case "setLimit":
        if let e = verify(given) ?? changePauses({ $0.change(limit: req["value"] as? Int ?? -1, at: Date()) }) { return reply(e) }
        publishNight()
        reply(nil)
    case "check":
        reply(verify(given))
    case "apply":
        if let e = verify(given) { return reply(e) }
        guard let cfg = req["config"] as? [String: Any] else { return reply("Empty settings.") }
        guard let sent = MastConfig.read(try? JSONSerialization.data(withJSONObject: cfg)) else { return reply("Empty settings.") }
        var next = sent.sanitized()
        if cfg["night"] == nil, let kept = readConfig()?.night { next.night = kept }
        guard let data = next.encoded(), (try? data.write(to: URL(fileURLWithPath: configPath), options: .atomic)) != nil else { return reply("The settings could not be saved.") }
        try? fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: configPath)
        reply(nil)
    case "setPin":
        if let e = verify(given) { return reply(e) }
        reply(setPin(req["new"] as? String ?? "", guarded: req["guarded"] as? Bool))
    case "pairPhone":
        if let e = verify(given) { return reply(e) }
        guard var p = pin else { return reply("There is no PIN yet.") }
        guard let text = req["secret"] as? String, let secret = PhoneCode.secret(text),
              let step = PhoneCode.match(req["code"] as? String ?? "", secret, at: Date(), used: 0) else { return reply("Wrong code. Type the one the phone shows now.") }
        p["phone"] = text; p["phoneStep"] = step; p["phoneFailures"] = 0; p["phoneLockUntil"] = nil; p["resetAt"] = nil
        pin = p; writeJSON(p, pinPath, mode: 0o600); allowed = nil
        reply(nil)
    case "unpairPhone":
        if let e = verify(given) { return reply(e) }
        if var p = pin { p["phone"] = nil; p["phoneStep"] = nil; pin = p; writeJSON(p, pinPath, mode: 0o600) }
        allowed = nil
        reply(nil)
    case "phoneCode":
        reply(checkPhone(req["code"] as? String ?? ""))
    case "phoneReset":
        guard pin?["phone"] != nil, let a = allowed, a.until > now, a.code == req["code"] as? String else { return reply("The code has expired. Ask for a new one.") }
        reply(setPin(req["new"] as? String ?? ""))
    case "guardPin":
        if let e = verify(given) { return reply(e) }
        guard var p = pin else { return reply("There is no PIN yet.") }
        p["guarded"] = req["value"] as? Bool ?? false; p["resetAt"] = nil
        pin = p; writeJSON(p, pinPath, mode: 0o600)
        reply(nil)
    case "leaving":
        if now - leavingSince > 600 { leavingSince = now }
        reply(nil)
    case "removePin":
        if let e = verify(given) { return reply(e) }
        try? fm.removeItem(atPath: pinPath); pin = nil; allowed = nil
        reply(nil)
    default:
        reply("Unknown command.")
    }
}

func publishStatus() {
    let p = pin
    var s: [String: Any] = ["pinSet": p != nil, "guarded": p?["guarded"] as? Bool ?? false, "phone": p?["phone"] != nil]
    if let lock = p?["lockUntil"] as? Double { s["lockUntil"] = lock }
    if let r = p?["resetAt"] as? Double { s["resetAt"] = r }
    writeJSON(s, statusPath, mode: 0o644)
}

// MARK: hosts

func loadAdult() -> [String] {
    guard let text = try? String(contentsOfFile: adultPath, encoding: .utf8) else { return [] }
    return text.split(separator: "\n").map(String.init).filter(validHost)
}

// MARK: night time

let nightStatePath = dir + "/night-state.json"
let nightPublicPath = dir + "/night.json"
var nightState: NightState? = FileManager.default.contents(atPath: nightStatePath).flatMap { try? JSONDecoder().decode(NightState.self, from: $0) }
func saveNight() {
    guard let n = nightState, let d = try? JSONEncoder().encode(n),
          let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return }
    writeJSON(o, nightStatePath, mode: 0o600)
}
var prevNight: Bool?
var nightWasOff = false
var lastLoop = Date()
var bundleIds: [String: (id: String, changed: Int)] = [:]

var asleepIds: Set<String> = []
var leavingSince = 0.0
var refused: (id: String, at: Double) = ("", 0)

func publishNight() {
    var out: [String: Any] = ["active": false]
    if let cfg = readConfig()?.night, cfg.active(at: Date()), let n = nightState {
        out = ["active": true, "enforcing": n.enforcing(at: Date().timeIntervalSince1970), "left": n.left, "natural": n.natural,
               "graceEnd": n.graceEnd, "pausedUntil": n.pausedUntil, "id": n.id, "to": cfg.to]
    }
    out["asleep"] = asleepIds.sorted()
    if blockingOff(at: Date().timeIntervalSince1970) { out["offUntil"] = pauses.until; out["dayOff"] = pauses.isDayOff }
    out["unblocksLeft"] = pauses.left; out["unblockLimit"] = pauses.limit; out["daysOffLeft"] = pauses.daysOffLeft
    if let n = pauses.nextLimit { out["nextLimit"] = n }
    if refused.at > 0 { out["refused"] = refused.id; out["refusedAt"] = refused.at }
    out["ts"] = Date().timeIntervalSince1970.rounded()
    writeJSON(out, nightPublicPath, mode: 0o644)
}

func bundleId(_ appPath: String) -> String? {
    let plist = appPath + "/Contents/Info.plist"
    var info = stat()
    guard stat(plist, &info) == 0 else { return nil }
    let changed = info.st_ctimespec.tv_sec &* 1_000_000_000 &+ info.st_ctimespec.tv_nsec
    if let c = bundleIds[appPath], c.changed == changed { return c.id.isEmpty ? nil : c.id }
    let id = ((NSDictionary(contentsOfFile: plist)?["CFBundleIdentifier"] as? String) ?? "").lowercased()
    bundleIds[appPath] = (id, changed)
    return id.isEmpty ? nil : id
}

func processes(of ids: Set<String>) -> [String: Set<Proc>] {
    var out = Dictionary(uniqueKeysWithValues: ids.map { ($0, Set<Proc>()) })
    guard !ids.isEmpty else { return out }
    let n = proc_listallpids(nil, 0)
    guard n > 0 else { return out }
    var pids = [pid_t](repeating: 0, count: Int(n) + 64)
    let m = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
    for pid in pids.prefix(Int(max(m, 0))) where pid > 1 && pid != getpid() {
        var buf = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 else { continue }
        let found = enclosingApps(String(cString: buf)).compactMap(bundleId).filter(ids.contains)
        if !found.isEmpty, let p = process(pid) { found.forEach { out[$0]!.insert(p) } }
    }
    return out
}

func process(_ pid: pid_t) -> Proc? {
    var i = proc_bsdinfo()
    let size = Int32(MemoryLayout<proc_bsdinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &i, size) == size else { return nil }
    return Proc(pid: pid, start: Double(i.pbi_start_tvsec) + Double(i.pbi_start_tvusec) / 1_000_000)
}

func signal(_ p: Proc, _ sig: Int32) { if process(p.pid) == p { kill(p.pid, sig) } }

// Which processes sleep is also kept in a file: if the daemon dies, the next one must be able to wake them.
let sleepPath = dir + "/asleep.json"
func readAsleep() -> Set<Proc> { FileManager.default.contents(atPath: sleepPath).flatMap { try? JSONDecoder().decode(Set<Proc>.self, from: $0) } ?? [] }
var sleeper = AppSleep(asleep: readAsleep())

func wakeAll() {
    readAsleep().union(sleeper.asleep).forEach { signal($0, SIGCONT) }
    try? FileManager.default.removeItem(atPath: sleepPath)
}

var gate = AppGate()
func tickApps() {
    guard let c = readConfig() else { return }
    let now = Date(), t = now.timeIntervalSince1970
    let off = blockingOff(at: t)
    var ids = gate.due(off ? [] : Set(c.blockedApps(at: now).map { $0.id.lowercased() }), now: t, grace: nightGrace)
    if !off, c.setupDone, c.night.active(at: now), nightState?.enforcing(at: t) == true { ids.formUnion(c.night.apps.map { $0.id.lowercased() }) }
    ids.subtract(protectedApps)
    if t - leavingSince < 60 { ids = [] }
    asleepIds = ids
    let before = sleeper.asleep
    let running = processes(of: ids)
    let o = sleeper.orders(running, now: t)
    if let id = running.first(where: { !$0.value.isDisjoint(with: o.refuse) })?.key { refused = (id, t) }
    if sleeper.asleep != before, let d = try? JSONEncoder().encode(before.union(sleeper.asleep)) { try? d.write(to: URL(fileURLWithPath: sleepPath), options: .atomic) }
    o.refuse.forEach { signal($0, SIGKILL) }
    o.stop.forEach { signal($0, SIGSTOP) }
    o.wake.forEach { signal($0, SIGCONT) }
    if sleeper.asleep != before, let d = try? JSONEncoder().encode(sleeper.asleep) { try? d.write(to: URL(fileURLWithPath: sleepPath), options: .atomic) }
}

func tickNight() {
    let now = Date()
    let gap = now.timeIntervalSince(lastLoop)
    lastLoop = now
    guard let cfg = readConfig()?.night, cfg.enabled else { prevNight = nil; nightWasOff = true; return }
    let justEnabled = nightWasOff
    nightWasOff = false
    let inNight = cfg.active(at: now)
    defer { prevNight = inNight }
    guard inNight else { return }
    let id = nightId(from: cfg.from, to: cfg.to, now: now)
    if justEnabled || nightState?.id != id {
        // "natural" start: we saw the transition into night ourselves; otherwise no postponing.
        // Woken during the night, or night time switched on during it: open work gets a minute. After a boot nothing is open yet.
        let natural = prevNight == false && gap < 10
        let woken = prevNight == false && gap >= 10
        nightState = .begin(id: id, now: now.timeIntervalSince1970, natural: natural, openWork: justEnabled || woken, grace: nightGrace)
        saveNight()
    }
    if blockingOff(at: now.timeIntervalSince1970), let n = nightState, n.pausedUntil < pauses.until { nightState?.rest(until: pauses.until, grace: nightGrace); saveNight() }
}

// MARK: hosts

var hostsKey = ""
func fileStamp(_ path: String) -> String {
    var i = stat()
    return stat(path, &i) == 0 ? "\(i.st_mtimespec.tv_sec).\(i.st_mtimespec.tv_nsec).\(i.st_size)" : "-"
}

func applyHosts() {
    var plan: (domains: [String], adult: Bool) = ([], false)
    if !args.contains("--remove") {
        guard let c = readConfig() else { print("config not readable, leaving hosts as is"); return }
        if !blockingOff(at: Date().timeIntervalSince1970) { plan = (c.blockedDomains(at: Date()), c.adult && c.setupDone) }
    }
    let inputs = plan.domains.joined(separator: " ") + "|\(plan.adult)|" + fileStamp(adultPath) + "|"
    if hostsKey == inputs + fileStamp(hostsPath) { return }
    defer { hostsKey = inputs + fileStamp(hostsPath) }
    var encoding = String.Encoding.utf8, current = ""
    if FileManager.default.fileExists(atPath: hostsPath) {
        guard let d = FileManager.default.contents(atPath: hostsPath) else { print("hosts not readable, leaving it as is"); return }
        if let s = String(data: d, encoding: .utf8) { current = s } else { encoding = .isoLatin1; current = String(data: d, encoding: .isoLatin1) ?? "" }
        if current.isEmpty && !d.isEmpty { return }
    }
    let next = HostsFile.render(current, domains: plan.domains, adult: plan.adult ? loadAdult() : [])
    if next == current { return }
    if dry { print(next); return }
    do { try next.write(toFile: hostsPath, atomically: false, encoding: encoding) } catch { print("write failed: \(error)"); return }
    for cmd in [["/usr/bin/dscacheutil", "-flushcache"], ["/usr/bin/killall", "-HUP", "mdnsResponder"]] {
        let p = Process(); p.executableURL = URL(fileURLWithPath: cmd[0]); p.arguments = Array(cmd.dropFirst()); try? p.run(); p.waitUntilExit()
    }
    print("hosts updated")
}

// MARK: browsers
// Forced policies for all users. With "Secure DNS" browsers resolve names over HTTPS and ignore /etc/hosts, so it is
// turned off. A blocklist closes the same sites with every subdomain, which the hosts file cannot do.
// Only sites closed at all hours go in: a browser that misses the change takes up to 15 minutes to notice it.
// Firefox reads its policy only when it starts, so there only the adult sites are listed; install.sh turns off its DNS.
let chromiumBrowsers = ["com.google.Chrome", "com.microsoft.Edge", "com.brave.Browser", "com.vivaldi.Vivaldi",
                        "org.chromium.Chromium", "company.thebrowser.Browser"]

let ownSitesPath = dir + "/policy-sites.json"
var ownSites = Set(FileManager.default.contents(atPath: ownSitesPath).flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? [])

func popularAdult() -> [String] {
    ((try? String(contentsOfFile: dir + "/adult-popular.txt", encoding: .utf8)) ?? "").split(separator: "\n").map(String.init).filter(validHost)
}

func applyBrowserPolicies() {
    let c = readConfig()
    if c == nil && !args.contains("--remove") { return }
    let off = blockingOff(at: Date().timeIntervalSince1970)
    let adult = !off && c.map { $0.adult && $0.setupDone } == true ? popularAdult() : []
    let own = off ? [] : c?.alwaysBlockedSites ?? []
    let sites = Array((own + adult.filter { !own.contains($0) }).prefix(900))
    let changed = chromiumBrowsers.filter { applyBrowserPolicy($0, sites: sites) }
    if !changed.isEmpty, policyDir == "/Library/Managed Preferences" { postPolicyChange(changed) }
    if !dry { tellBrowsers(changed) }
    applyFirefox(args.contains("--remove") ? [] : adult.map { "*://*.\($0)/*" })
    let next = Set(args.contains("--remove") ? [] : sites)
    if next != ownSites, !dry { ownSites = next; try? JSONEncoder().encode(next.sorted()).write(to: URL(fileURLWithPath: ownSitesPath), options: .atomic) }
}

/// A running program keeps the forced settings it has read until macOS announces a change, as it does for a profile.
/// Never restart cfprefsd for this: programs that are open then miss every later announcement.
func postPolicyChange(_ domains: [String]) {
    guard let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_CFPreferencesPostValuesChangedInDomains") else {
        print("macOS cannot announce changed policies: browsers notice after a restart"); return
    }
    unsafeBitCast(f, to: (@convention(c) (CFArray) -> Void).self)(domains as CFArray)
}

/// Chromium watches only the policy file of the login name and reads the shared one every 15 minutes. So an empty file
/// of each name is written anew after a change, and the browser reads everything within seconds.
/// For a program that was opened from the Dock the login name can be "root", whoever uses the Mac.
func tellBrowsers(_ changed: [String]) {
    let fm = FileManager.default, remove = args.contains("--remove")
    var users = ["root"]
    setpwent()
    while let u = getpwent()?.pointee { if u.pw_uid >= 500, String(cString: u.pw_dir).hasPrefix("/Users/") { users.append(String(cString: u.pw_name)) } }
    endpwent()
    for folder in Set(users).map({ policyDir + "/" + $0 }) {
        for id in remove ? chromiumBrowsers : changed {
            let path = folder + "/" + id + ".plist"
            // a file with rules in it belongs to an administrator: only its date changes
            if let d = NSDictionary(contentsOfFile: path), d.count > 0 { utimes(path, nil); continue }
            if remove { try? fm.removeItem(atPath: path); continue }
            try? fm.createDirectory(atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
            guard let empty = try? PropertyListSerialization.data(fromPropertyList: [String: Any](), format: .xml, options: 0) else { continue }
            try? empty.write(to: URL(fileURLWithPath: path), options: .atomic)
            try? fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: path)
        }
        if remove { rmdir(folder) }
    }
}

func applyFirefox(_ patterns: [String]) {
    let path = args.contains("--policy-dir") ? policyDir + "/org.mozilla.firefox" : "/Library/Preferences/org.mozilla.firefox"
    let now = (NSDictionary(contentsOfFile: path + ".plist")?["WebsiteFilter"] as? [String: Any])
    if now?["Block"] as? [String] ?? [] == patterns || dry { return }
    if let b = now?["Block"] as? [String], !b.allSatisfy({ p in popularAdult().contains { p == "*://*.\($0)/*" } }) { return }
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
    p.arguments = patterns.isEmpty ? ["delete", path, "WebsiteFilter"]
        : ["write", path, "WebsiteFilter", "{Block = (" + patterns.map { "\"\($0)\"" }.joined(separator: ",") + ");}"]
    p.standardError = FileHandle.nullDevice
    try? p.run(); p.waitUntilExit()
}

func applyBrowserPolicy(_ id: String, sites: [String]) -> Bool {
    let fm = FileManager.default
    let path = policyDir + "/" + id + ".plist"
    var dict = fm.contents(atPath: path)
        .flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] } ?? [:]
    let before = dict as NSDictionary
    let remove = args.contains("--remove")
    if !remove || dict["DnsOverHttpsMode"] as? String == "off" { dict["DnsOverHttpsMode"] = remove ? nil : "off" }
    // entries of an administrator stay: only what Mast added last time is taken out
    let list = (dict["URLBlocklist"] as? [String] ?? []).filter { !ownSites.contains($0) } + (remove ? [] : sites)
    dict["URLBlocklist"] = list.isEmpty ? nil : list
    if before == dict as NSDictionary { return false }
    if dry { print("\(id): DnsOverHttpsMode = \(dict["DnsOverHttpsMode"] ?? "remove"), \(list.count) sites"); return false }
    if dict.isEmpty { try? fm.removeItem(atPath: path); return true }
    if !fm.fileExists(atPath: policyDir) {
        try? fm.createDirectory(atPath: policyDir, withIntermediateDirectories: true)
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: policyDir)
    }
    guard let data = try? PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0) else { return false }
    do { try data.write(to: URL(fileURLWithPath: path), options: .atomic) } catch { print("policy of \(id) not written: \(error)"); return false }
    try? fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: path)
    return true
}

func slowCycle() {
    NSTimeZone.resetSystemTimeZone()
    guardConfig()
    pin = readJSON(pinPath)
    if let p = pin, let r = p["resetAt"] as? Double, Date().timeIntervalSince1970 >= r {
        try? FileManager.default.removeItem(atPath: pinPath); pin = nil
    }
    publishStatus()
    applyHosts()
    applyBrowserPolicies()
}

// MARK: main

// Without root this is a trial run. It must name every path, or it would act on the real settings and close real apps.
if geteuid() != 0, !dry, !["--dir", "--hosts", "--request", "--result", "--policy-dir"].allSatisfy({ args.contains($0) }) {
    FileHandle.standardError.write(Data("Not root: give --dir, --hosts, --request, --result and --policy-dir, or use --dry.\n".utf8))
    exit(64)
}

umask(0o077)

if args.contains("--reset-pin") {
    try? FileManager.default.removeItem(atPath: pinPath); pin = nil
    publishStatus()
    exit(0)
}
if args.contains("--remove") { wakeAll() }
if args.contains("--once") || args.contains("--dry") || args.contains("--remove") {
    if !dry, let r = takeRequest() { handle(r) }
    slowCycle()
    exit(0)
}
var stopping: sig_atomic_t = 0
signal(SIGTERM) { _ in stopping = 1 }
signal(SIGINT) { _ in stopping = 1 }

let requestFolder = open((requestPath as NSString).deletingLastPathComponent, O_EVTONLY)
let folderEvents = kqueue()
if requestFolder >= 0, folderEvents >= 0 {
    var watch = kevent(ident: UInt(requestFolder), filter: Int16(EVFILT_VNODE), flags: UInt16(EV_ADD | EV_CLEAR), fflags: UInt32(NOTE_WRITE), data: 0, udata: nil)
    kevent(folderEvents, &watch, 1, nil, 0, nil)
}
func waitForRequest() {
    let end = ProcessInfo.processInfo.systemUptime + 1
    Thread.sleep(forTimeInterval: 0.1)
    var info = stat()
    while stopping == 0, lstat(requestPath, &info) != 0 {
        let left = end - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return }
        var event = kevent(), limit = timespec(tv_sec: 0, tv_nsec: Int(min(left, 0.99) * 1_000_000_000))
        if kevent(folderEvents, nil, 0, &event, 1, &limit) < 0, errno != EINTR { Thread.sleep(forTimeInterval: left); return }
    }
}

var counter = 0, wasOff = false
while stopping == 0 {
    autoreleasepool {
        var asked = false
        if let r = takeRequest(), !r.isEmpty { handle(r); publishStatus(); asked = true }
        _ = changePauses { $0.roll(to: Date()); return nil }
        tickNight()
        tickApps()
        publishNight()
        let off = blockingOff(at: Date().timeIntervalSince1970)
        if asked || counter % 20 == 0 || off != wasOff { slowCycle() }
        wasOff = off
    }
    counter += 1
    waitForRequest()
}
wakeAll()
