import Foundation
import os

/// The two protected folders Disbar edits (issue #11). Only Full Disk Access covers them: tested on
/// macOS 27.3, a folder-only grant for Control Center's container still fails macOS's separate "data
/// from other apps" check, and the folder picker won't add ~/Library/Preferences at all (anyone can
/// read it, but writes to com.apple.universalaccess are refused without Full Disk Access).
enum FileAccess {
    /// Control Center's group container: the "Allow in the Menu Bar" list (menu bar icon).
    static let controlCenterFolder = "~/Library/Group Containers/group.com.apple.controlcenter"
    /// com.apple.universalaccess, where macOS keeps the apps whose Live Activity is hidden.
    static let preferencesFolder = "~/Library/Preferences"

    /// Disbar can read (and so edit) Control Center's preferences.
    nonisolated static func controlCenterReadable() -> Bool {
        ControlCenterMenuBarHider.fullDiskAccessGranted()
    }

    private static let probeKey = "DisbarAccessCheck"
    private static let cache = OSAllocatedUnfairLock<(writable: Bool, checked: Date)?>(initialState: nil)

    /// Disbar can save com.apple.universalaccess. Anyone can read that file, but macOS refuses writes
    /// without access to ~/Library/Preferences, so this writes a throwaway key and removes it again.
    /// The answer is reused for `maxAge` seconds, since each check starts two processes.
    nonisolated static func preferencesWritable(maxAge: TimeInterval = 30) -> Bool {
        if let cached = cache.withLock({ $0 }), Date().timeIntervalSince(cached.checked) < maxAge {
            return cached.writable
        }
        let writable = run(["write", "com.apple.universalaccess", probeKey, "-bool", "true"])
        if writable { _ = run(["delete", "com.apple.universalaccess", probeKey]) }
        cache.withLock { $0 = (writable, Date()) }
        return writable
    }

    private static func run(_ arguments: [String]) -> Bool {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        proc.arguments = arguments
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        do { try proc.run() } catch { return false }
        proc.waitUntilExit()
        return proc.terminationStatus == 0
    }
}
