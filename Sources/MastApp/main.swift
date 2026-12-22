import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    if let i = CommandLine.arguments.firstIndex(of: "--render") {
        renderScreens(to: CommandLine.arguments.dropFirst(i + 1).first ?? "build/screens")
        exit(0)
    }
    // One Mast per user: a second start only opens the window of the first.
    let lock = open((Paths.sandbox ?? NSTemporaryDirectory()) + "/app.mast.lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    if lock >= 0, flock(lock, LOCK_EX | LOCK_NB) != 0 {
        // launchd would start us again and again, so its copy waits here until the other one ends
        if CommandLine.arguments.contains("--background") { flock(lock, LOCK_EX) } else {
        DistributedNotificationCenter.default().postNotificationName(openRequest, object: nil, userInfo: nil, deliverImmediately: true)
        exit(0)
        }
    }
    let delegate = App()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    log("started")
    withExtendedLifetime(delegate) { app.run() }
}
