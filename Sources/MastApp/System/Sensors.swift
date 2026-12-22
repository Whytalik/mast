// What the Mac is doing: calls, sound, camera, video.
import AppKit
import CoreAudio
import CoreMediaIO
import IOKit.pwr_mgt
import MastCore

// Explicit "pause" (not a toggle): something already paused will not start playing.
func pauseMedia() {
    guard let h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW),
          let s = dlsym(h, "MRMediaRemoteSendCommand") else { return log("pause unavailable") }
    typealias Send = @convention(c) (Int32, CFDictionary?) -> Bool
    log("pausing video: \(unsafeBitCast(s, to: Send.self)(1, nil))")
}

// Something keeps the display awake (video, call): not a rest, even with no mouse activity.
func screenHeldAwake() -> Bool {
    var ref: Unmanaged<CFDictionary>?
    guard IOPMCopyAssertionsStatus(&ref) == kIOReturnSuccess,
          let d = ref?.takeRetainedValue() as? [String: Int] else { return false }
    return (d["PreventUserIdleDisplaySleep"] ?? 0) > 0 || (d["NoDisplaySleepAssertion"] ?? 0) > 0
}

// Processes currently recording from the microphone (input) or playing sound (output).
func audioApps(input: Bool) -> [String] {
    func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }
    let system = AudioObjectID(kAudioObjectSystemObject)
    var list = address(kAudioHardwarePropertyProcessObjectList)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr else { return [] }
    var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &ids) == noErr else { return [] }
    return ids.compactMap { id in
        var running: UInt32 = 0
        var n = UInt32(MemoryLayout<UInt32>.size)
        var a = address(input ? kAudioProcessPropertyIsRunningInput : kAudioProcessPropertyIsRunningOutput)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &n, &running) == noErr, running != 0 else { return nil }
        var name: Unmanaged<CFString>?
        var m = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var b = address(kAudioProcessPropertyBundleID)
        AudioObjectGetPropertyData(id, &b, 0, nil, &m, &name)
        let bundle = name?.takeRetainedValue() as String? ?? ""
        // system services (Siri, dictation, sounds) are neither a call nor a player
        let ignored = ["corespeech", "com.apple.siri", "assistantd", "systemsound", "app.mast.Mast"]
        return ignored.contains { bundle.lowercased().contains($0) } ? nil : bundle
    }
}

/// The name of the app a call is in. Sound of Safari comes from a helper of WebKit.
func appName(ofFamily f: String) -> String? {
    if f == "com.apple.webkit" { return "Safari" }
    return NSWorkspace.shared.runningApplications.first { $0.activationPolicy == .regular && CallTracker.family($0.bundleIdentifier ?? "") == f }?.localizedName
}

func cameraOn() -> Bool {
    func address(_ selector: Int) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(selector),
                                  mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                  mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }
    let system = CMIOObjectID(kCMIOObjectSystemObject)
    var list = address(kCMIOHardwarePropertyDevices)
    var size: UInt32 = 0, used: UInt32 = 0
    guard CMIOObjectGetPropertyDataSize(system, &list, 0, nil, &size) == 0 else { return false }
    var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
    guard CMIOObjectGetPropertyData(system, &list, 0, nil, size, &used, &ids) == 0 else { return false }
    return ids.contains { id in
        var running: UInt32 = 0
        var a = address(kCMIODevicePropertyDeviceIsRunningSomewhere)
        return CMIOObjectGetPropertyData(id, &a, 0, nil, 4, &used, &running) == 0 && running != 0
    }
}

// Resume after a break: explicit "play", only if something was playing before the pause.
func playMedia() {
    guard let h = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW),
          let s = dlsym(h, "MRMediaRemoteSendCommand") else { return }
    typealias Send = @convention(c) (Int32, CFDictionary?) -> Bool
    log("resuming video: \(unsafeBitCast(s, to: Send.self)(0, nil))")
}
