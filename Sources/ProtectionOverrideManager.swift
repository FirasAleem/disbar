import AppKit
import CoreFoundation
import Darwin
import Foundation
import notify

struct DetectedClient: Identifiable, Hashable {
    let id: String // Client identifier passed to _AXAPIUsage* (bundle ID or executable path)
    let displayName: String
    var isLiveActivityHidden: Bool
}

enum ProtectionOverrideManager {
    private static let universalAccessDomain = "com.apple.universalaccess" as CFString

    private typealias GetHiddenFn = @convention(c) (CFString) -> Bool
    private typealias SetHiddenFn = @convention(c) (CFString, Bool) -> Void

    private static let libAccessibilityHandle: UnsafeMutableRawPointer? = dlopen("/usr/lib/libAccessibility.dylib", RTLD_LAZY)

    private static let getHiddenSymbol: GetHiddenFn? = {
        guard let handle = libAccessibilityHandle,
              let sym = dlsym(handle, "_AXAPIUsageLiveActivityHiddenForClient") else {
            return nil
        }
        return unsafeBitCast(sym, to: GetHiddenFn.self)
    }()

    private static let setHiddenSymbol: SetHiddenFn? = {
        guard let handle = libAccessibilityHandle,
              let sym = dlsym(handle, "_AXAPIUsageSetLiveActivityHiddenForClient") else {
            return nil
        }
        return unsafeBitCast(sym, to: SetHiddenFn.self)
    }()

    static var isPrivateAPIAvailable: Bool {
        getHiddenSymbol != nil && setHiddenSymbol != nil
    }

    static func isLiveActivityHidden(forClient clientID: String) -> Bool {
        hiddenClientsList().contains(clientID)
    }

    static func setLiveActivityHidden(_ hidden: Bool, forClient clientID: String) {
        setLiveActivitiesHidden(hidden, forClients: [clientID])
    }

    /// Reads the list from disk via `defaults`, not this process's preferences cache: a rejected
    /// write stays in the cache, so reading it back here would report it as applied.
    static func hiddenClientsList() -> [String] {
        guard let data = runDefaults(["export", universalAccessDomain as String, "-"]),
              let prefs = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else {
            return []
        }
        return prefs[hiddenClientsKey] as? [String] ?? []
    }

    private static let hiddenClientsKey = "APIUsageLiveActivityHiddenClients"

    /// `_AXAPIUsageSetLiveActivityHiddenForClient` writes com.apple.universalaccess from inside this
    /// process, which macOS 27.3 rejects ("setting these preferences requires user-preference-write or
    /// file-write-data sandbox access"), so AXVisualSupportAgent never sees it. `/usr/bin/defaults`,
    /// run with Disbar's Full Disk Access, persists it; the notification makes the agent re-read it.
    private static func setLiveActivitiesHidden(_ hidden: Bool, forClients ids: [String]) {
        let current = hiddenClientsList()
        let updated = hidden
            ? current + ids.filter { !current.contains($0) }
            : current.filter { !ids.contains($0) }
        guard updated != current else { return }
        _ = runDefaults(["write", universalAccessDomain as String, hiddenClientsKey, "-array"] + updated)
        notify_post("com.apple.accessibility.api-usage.live-activity-hidden-clients.changed")
    }

    private static func runDefaults(_ arguments: [String]) -> Data? {
        let proc = Process()
        let out = Pipe()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        proc.arguments = arguments
        proc.standardOutput = out
        proc.standardError = FileHandle.nullDevice
        guard (try? proc.run()) != nil else { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        return proc.terminationStatus == 0 ? data : nil
    }

    static func detectedClients() -> [DetectedClient] {
        CFPreferencesAppSynchronize(universalAccessDomain)

        var clientsByID: [String: String] = [:]

        // 1. Parse DisplayInUseState from com.apple.universalaccess for all active/recent apps
        if let stateData = CFPreferencesCopyValue(
            "DisplayInUseState" as CFString,
            universalAccessDomain,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        ) as? Data,
           let plist = try? PropertyListSerialization.propertyList(from: stateData, options: [], format: nil) as? [String: Any],
           let entries = plist["clients"] as? [[String: Any]] {
            for entry in entries {
                guard let clientDict = entry["client"] as? [String: Any],
                      let identityKey = clientDict["identityKey"] as? String else {
                    continue
                }
                let clientID = normalizeIdentityKey(identityKey)
                let displayName = (clientDict["displayName"] as? String) ?? clientID
                clientsByID[clientID] = displayName
            }
        }

        // 2. Include any already-hidden clients from APIUsageLiveActivityHiddenClients
        let hidden = hiddenClientsList()
        for hiddenID in hidden where clientsByID[hiddenID] == nil {
            clientsByID[hiddenID] = friendlyName(for: hiddenID)
        }

        return clientsByID.map { id, name in
            DetectedClient(
                id: id,
                displayName: name,
                isLiveActivityHidden: hidden.contains(id)
            )
        }
        .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    static func setLiveActivityHiddenForAllDetected(_ hidden: Bool) {
        setLiveActivitiesHidden(hidden, forClients: detectedClients().map(\.id))
    }

    private static func normalizeIdentityKey(_ key: String) -> String {
        if key.hasPrefix("bundle:") {
            return String(key.dropFirst("bundle:".count))
        }
        if key.hasPrefix("path:") {
            return String(key.dropFirst("path:".count))
        }
        return key
    }

    private static func friendlyName(for clientID: String) -> String {
        if clientID.hasPrefix("/") {
            return URL(fileURLWithPath: clientID).lastPathComponent
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: clientID) {
            return url.deletingPathExtension().lastPathComponent
        }
        return clientID
    }
}
