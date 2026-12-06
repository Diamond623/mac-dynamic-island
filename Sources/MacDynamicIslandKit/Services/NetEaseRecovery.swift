import AppKit
import CoreAudio

extension MediaController {
    /// NetEase can briefly drop its Now Playing metadata between tracks. Keep
    /// the existing song across that gap, then let normal clearing take over
    /// if the player never sends a replacement.
    func bridgeNetEaseTrackChange(_ snapshot: NowPlayingFeed.Snapshot) -> Bool {
        guard snapshot.isEmpty,
              track != nil,
              let pid = displayedPlayerPID,
              bundleIdentifierForPID(pid) == "com.netease.163music",
              isProcessRunning(pid) else {
            neteaseEmptyReportSince = nil
            return false
        }
        let now = ProcessInfo.processInfo.systemUptime
        if let started = neteaseEmptyReportSince {
            return now - started < 4
        }
        neteaseEmptyReportSince = now
        askForFreshReport()
        return true
    }

    func recoverNetEaseIfSilent() {
        guard track == nil, !retryingNowPlaying,
              let player = NSRunningApplication.runningApplications(withBundleIdentifier: "com.netease.163music").first,
              Self.hasAudioOutput(pid: player.processIdentifier) else {
            emptyAudioChecks = 0
            return
        }
        emptyAudioChecks += 1
        let now = ProcessInfo.processInfo.systemUptime
        if emptyAudioChecks >= 3, now - lastRecoveryRestart >= 60 {
            lastRecoveryRestart = now
            emptyAudioChecks = 0
            if feedAvailable {
                feed.stop()
                feed.start()
            } else if fallbackReason == .keptStopping || fallbackReason == .reportsNothing {
                retryNowPlaying(userAsked: false)
            }
        } else if feedAvailable {
            askForFreshReport()
        }
    }

    private static func hasAudioOutput(pid: pid_t) -> Bool {
        var pid = pid
        var object = AudioObjectID(kAudioObjectUnknown)
        var count = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
                                                  mScope: kAudioObjectPropertyScopeGlobal,
                                                  mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                         UInt32(MemoryLayout<pid_t>.size), &pid, &count, &object) == noErr,
              object != kAudioObjectUnknown else { return false }
        address.mSelector = kAudioProcessPropertyIsRunningOutput
        var active: UInt32 = 0
        return AudioObjectGetPropertyData(object, &address, 0, nil, &count, &active) == noErr && active != 0
    }
}
