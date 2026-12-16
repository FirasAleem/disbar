import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import os

@MainActor
final class ControlCenterMenuBarHider {
    static let shared = ControlCenterMenuBarHider()

    private let targetBundleID = "com.apple.accessibility.AXVisualSupportAgent"
    private let statusItemKey = "NSStatusItem VisibleCC Item-0"

    private let workQueue = DispatchQueue(label: "com.stuible.Disbar.ControlCenterHider", qos: .utility)

    private var isRunning = false
    private var isApplying = false
    private var isDragging = false
    private var lastMenuBarRestart: Date = .distantPast
    private var lastDragAttempt: Date = .distantPast
    private var workspaceObservers: [NSObjectProtocol] = []
    private var verifyTimer: Timer?
    private var logWatcher: LiveActivityLogWatcher?
    private var pendingEventWork: DispatchWorkItem?

    private(set) var statusError: String?
    private(set) var isApplied: Bool = false
    private(set) var iconCurrentlyVisible: Bool = false

    private var controlCenterPrefsDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Group Containers/group.com.apple.controlcenter/Library/Preferences")
    }

    private var controlCenterDomainPath: String {
        controlCenterPrefsDir
            .appendingPathComponent("group.com.apple.controlcenter")
            .path
    }

    private var controlCenterPlistURL: URL {
        controlCenterPrefsDir
            .appendingPathComponent("group.com.apple.controlcenter.plist")
    }

    private init() {}

    /// Checks whether this process has Full Disk Access to read the Control Center group container.
    var hasFullDiskAccess: Bool {
        if FileManager.default.isReadableFile(atPath: controlCenterPlistURL.path) {
            return true
        }
        return (try? FileManager.default.contentsOfDirectory(atPath: controlCenterPrefsDir.path)) != nil
    }

    func start(forceRestart: Bool = false) {
        if !didStartOnce {
            didStartOnce = true
            launchWindowEnds = Date().addingTimeInterval(Self.launchWindow)
            restartFirstUntil = launchWindowEnds
        }
        guard !isRunning else {
            if forceRestart { ensureHidden(forceRestart: true) }
            return
        }
        isRunning = true
        statusError = nil

        installObservers()
        ensureHidden(forceRestart: forceRestart)

        logWatcher = LiveActivityLogWatcher { [weak self] in
            DispatchQueue.main.async { self?.handleLogEvent() }
        }
        logWatcher?.start()

        verifyTimer?.invalidate()
        verifyTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.ensureHidden(forceRestart: false)
            }
        }
    }

    /// Stops background watchers without reverting the Control Center preference (used on app termination).
    func stopWatchers() {
        guard isRunning else { return }
        isRunning = false
        verifyTimer?.invalidate()
        verifyTimer = nil
        logWatcher?.stop()
        logWatcher = nil
        removeObservers()
    }

    /// Stops watchers AND restores macOS defaults for AXVisualSupportAgent (used when user disables hiding or switches engine).
    func disableAndRestore() {
        stopWatchers()
        isApplied = false
        iconCurrentlyVisible = false
        statusError = nil

        let domain = controlCenterDomainPath
        let target = targetBundleID
        let key = statusItemKey

        workQueue.async {
            Self.runProcess("/usr/bin/defaults", arguments: ["-currentHost", "delete", target, key])
            _ = Self.removeFromTrackedApplications(domainPath: domain, targetBundleID: target)
            Self.runProcess("/usr/bin/killall", arguments: ["MenuBarAgent"])
        }
    }

    /// Live check (needs Protection Override/Accessibility): is the Protection Override icon on screen right now?
    nonisolated static func isIconVisibleNow() -> Bool? {
        guard AXIsProcessTrusted() else { return nil }
        return findVisibleAXVisualSupportIconFrame() != nil
    }

    /// Same as disableAndRestore, but waits for the restore to finish (used by Uninstall before quitting).
    func restoreSynchronously() {
        stopWatchers()
        isApplied = false
        let domain = controlCenterDomainPath
        let target = targetBundleID
        let key = statusItemKey
        workQueue.sync {
            Self.runProcess("/usr/bin/defaults", arguments: ["-currentHost", "delete", target, key])
            _ = Self.removeFromTrackedApplications(domainPath: domain, targetBundleID: target)
            Self.runProcess("/usr/bin/killall", arguments: ["MenuBarAgent"])
        }
    }

    /// Verifies preferences, restarts MenuBarAgent if needed, and auto-removes the icon via Cmd-drag if still visible.
    /// A Live Activity started or the fallback icon was re-shown: hide immediately, then re-check
    /// shortly after (macOS registers the new client in DisplayInUseState a moment later).
    private func handleLogEvent() {
        pendingEventWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.ensureHidden(forceRestart: false)
            for delay in [1.0, 2.5] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    if ProtectionOverrideManager.isPrivateAPIAvailable {
                        ProtectionOverrideManager.setLiveActivityHiddenForAllDetected(true)
                    }
                    if delay == 2.5 { self?.ensureHidden(forceRestart: false) }
                }
            }
        }
        pendingEventWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    func ensureHidden(forceRestart: Bool = false) {
        guard isRunning || forceRestart else { return }

        if ProtectionOverrideManager.isPrivateAPIAvailable {
            ProtectionOverrideManager.setLiveActivityHiddenForAllDetected(true)
            if let bid = Bundle.main.bundleIdentifier {
                ProtectionOverrideManager.setLiveActivityHidden(true, forClient: bid)
            }
        }

        guard hasFullDiskAccess else {
            isApplied = false
            statusError = "Grant Full Disk Access to update macOS's Menu Bar allowlist."
            return
        }
        guard !isApplying else { return }
        isApplying = true

        let domain = controlCenterDomainPath
        let target = targetBundleID
        let key = statusItemKey
        // Restarting MenuBarAgent redraws the whole menu bar, so automatic restarts are budgeted
        // (see RestartBudget). Reapply (forceRestart) is always allowed.
        let canRestart = forceRestart
            || (Self.automaticRestartsRemaining > 0 && Date().timeIntervalSince(lastMenuBarRestart) > 10.0)
        let previousMenuBarPID = NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.MenuBarAgent"
        ).first?.processIdentifier

        // Escalation: the live allowed->disallowed flip can go unnoticed by MenuBarAgent (seen right
        // after login, while other login items are still registering status items). The prefs on disk
        // are correct, so nothing above would restart MenuBarAgent and the icon stays forever. Once the
        // flip has failed, restart MenuBarAgent (what Reapply does) so it re-reads isAllowed=false.
        // This spends the restart budget; once it's empty only the flip (with backoff) is retried.
        let inLaunchWindow = Date() < launchWindowEnds
        let mayEscalate = !forceRestart
            && Self.automaticRestartsRemaining > 0
            && consecutiveDragFailures >= Self.flipsBeforeRestart
            && AXIsProcessTrusted()
            && automaticActionDue
        // While the icon is (or was just) showing, look on every check, even during a long wait,
        // so a hide is noticed and the episode closes even if Disbar isn't attempting anything.
        let watchIcon = !forceRestart && AXIsProcessTrusted() && Self.episodeActive

        workQueue.async { [weak self] in
            // Re-check on screen right before escalating so a stale flag never triggers a restart.
            var escalate = false
            var confirmedHidden = false
            if mayEscalate || watchIcon {
                if Self.findVisibleAXVisualSupportIconFrame() != nil {
                    Self.noteIconVisible(inLaunchWindow: inLaunchWindow)
                    escalate = mayEscalate
                } else {
                    confirmedHidden = Self.noteIconAbsent()
                }
            }
            let result = Self.applyIfNeeded(
                domainPath: domain,
                targetBundleID: target,
                statusItemKey: key,
                forceRestart: forceRestart || escalate,
                allowRestart: canRestart || escalate,
                userRequested: forceRestart
            )

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isApplying = false
                if confirmedHidden {
                    // Icon has stayed gone: the episode is over, start fresh next time.
                    self.resetEpisodePacing()
                    self.iconCurrentlyVisible = false
                }
                switch result {
                case .alreadyApplied, .applied:
                    self.isApplied = true
                    self.statusError = nil
                    if case .applied(let restarted) = result, restarted {
                        self.lastMenuBarRestart = Date()
                        if escalate {
                            // Give the live flip fresh attempts against the new MenuBarAgent.
                            self.consecutiveDragFailures = 0
                            self.recordAutomaticAction()
                        }
                    }
                    self.removeIconIfVisible(
                        manual: forceRestart,
                        expectedNewPIDAfter: { if case .applied(true) = result { return previousMenuBarPID } else { return nil } }()
                    )
                case .failed(let message):
                    self.isApplied = false
                    self.statusError = message
                }
            }
        }
    }

    // MARK: - Automated Cmd-Drag Icon Removal

    private var consecutiveDragFailures = 0
    /// Automatic MenuBarAgent restarts are budgeted per "episode" (the icon showing until Disbar
    /// sees it hidden again):
    ///   - Launch: up to 3 restarts (restart, 1 flip, restart, 1 flip, final restart).
    ///   - Any later episode: 1 restart, then only flips with backoff.
    ///   - The budget re-arms (to 1) only after the icon was visible and then stays hidden for
    ///     `confirmHiddenAfter` (a brief gap while MenuBarAgent restarts doesn't count), so the menu
    ///     bar is never restarted twice without a real successful hide in between (launch excepted).
    /// All bookkeeping is under one lock and the restart is taken right before `killall`.
    private struct RestartBudget {
        var remaining = 3
        var episodeActive = false
        /// The current episode began during the launch window (1 flip between restarts, not 2).
        var launchEpisode = false
        /// When the icon was first seen missing in the current run of "not visible" observations.
        var hiddenSince: Date?
    }
    private nonisolated static let confirmHiddenAfter: TimeInterval = 60
    private nonisolated static let budget = OSAllocatedUnfairLock(initialState: RestartBudget())
    private nonisolated static let launchWindow: TimeInterval = 120

    private nonisolated static let log = Logger(subsystem: "com.stuible.Disbar", category: "menubar")

    nonisolated static var automaticRestartsRemaining: Int { budget.withLock { $0.remaining } }
    nonisolated static var episodeActive: Bool { budget.withLock { $0.episodeActive } }

    /// Failed flips allowed before the next restart: 1 at launch, 2 later. Once restarts are used
    /// up, flips stop after 2 failures and resume on the long cooldown.
    nonisolated static var flipsBeforeRestart: Int {
        budget.withLock { ($0.launchEpisode && $0.remaining > 0) ? 1 : 2 }
    }

    /// The icon is on screen. Starting a new episode outside the launch window caps the budget at 1.
    private nonisolated static func noteIconVisible(inLaunchWindow: Bool) {
        budget.withLock { b in
            b.hiddenSince = nil
            guard !b.episodeActive else { return }
            b.episodeActive = true
            b.launchEpisode = inLaunchWindow
            if !inLaunchWindow { b.remaining = min(b.remaining, 1) }
        }
    }

    /// The icon isn't on screen. Once it has stayed missing for `confirmHiddenAfter` after an
    /// episode, that's a success: close the episode and re-arm one restart. Returns true then.
    private nonisolated static func noteIconAbsent() -> Bool {
        let now = Date()
        let rearmed = budget.withLock { b -> Bool in
            if b.hiddenSince == nil { b.hiddenSince = now }
            guard b.episodeActive, let since = b.hiddenSince,
                  now.timeIntervalSince(since) >= confirmHiddenAfter else { return false }
            b.episodeActive = false
            b.remaining = 1
            return true
        }
        if rearmed { log.notice("Icon stayed hidden; automatic restart budget re-armed (1)") }
        return rearmed
    }

    private nonisolated static func takeAutomaticRestart() -> Bool {
        let left = budget.withLock { b -> Int? in
            guard b.remaining > 0 else { return nil }
            b.remaining -= 1
            return b.remaining
        }
        if let left {
            log.notice("Automatic MenuBarAgent restart (\(left) left until the icon is hidden)")
        } else {
            log.notice("Skipped MenuBarAgent restart: no automatic restarts left until the icon is hidden")
        }
        return left != nil
    }

    /// After two failed flips, wait 2m, 4m, 8m ... (max 30m) before trying the flip again.
    private var flipCooldownRounds = 0
    private var flipCooldown: TimeInterval { min(120 * pow(2, Double(flipCooldownRounds)), 30 * 60) }

    /// Pacing within an episode: each automatic step (restart or flip) waits twice as long as the
    /// previous gap: 10s, 20s, 40s, 80s, 160s, then 5 minutes. Resets once the icon stays hidden.
    private var episodeActions = 0
    private var lastAutomaticAction: Date = .distantPast
    private var automaticActionDue: Bool {
        guard episodeActions > 0 else { return true }
        let gap = min(10 * pow(2, Double(episodeActions - 1)), 300)
        return Date().timeIntervalSince(lastAutomaticAction) >= gap
    }
    private func recordAutomaticAction() {
        episodeActions += 1
        lastAutomaticAction = Date()
    }
    private func resetEpisodePacing() {
        episodeActions = 0
        consecutiveDragFailures = 0
        flipCooldownRounds = 0
    }

    private var didStartOnce = false
    private var launchWindowEnds: Date = .distantPast

    /// The icon must stay on screen this long before an automatic attempt, so we don't race
    /// MenuBarAgent while it is still registering status items (e.g. right after login).
    private let iconSettleDelay: TimeInterval = 3

    /// Shorter settle for the post-login restart path (a restart isn't sensitive to that race).
    private let loginSettleDelay: TimeInterval = 1.5

    /// Until this time (the launch window), the first automatic removal restarts MenuBarAgent
    /// directly instead of trying the live flip, which has never worked right after login.
    private var restartFirstUntil: Date?

    /// If AXVisualSupportAgent's icon is genuinely visible, removes it the way macOS expects:
    /// MenuBarAgent only treats a Cmd-drag-off as a *removal* (and persists isAllowed=false +
    /// unregisters the scene) when its in-memory state says the app is currently ALLOWED.
    /// If the plist already says false, the drag snaps back as "reordered". So we:
    ///   1. flip trackedApplications to isAllowed=true (live, no restart),
    ///   2. Cmd-drag the icon off once,
    ///   3. verify MenuBarAgent persisted isAllowed=false itself (else write false ourselves).
    private func removeIconIfVisible(manual: Bool, expectedNewPIDAfter oldPID: pid_t?) {
        guard isRunning || manual else { return }
        guard AXIsProcessTrusted() else { return }
        guard !isDragging else { return }
        if manual {
            consecutiveDragFailures = 0
        } else if consecutiveDragFailures >= 2,
                  Self.automaticRestartsRemaining == 0,
                  Date().timeIntervalSince(lastDragAttempt) > flipCooldown {
            // Out of restarts: retry the flip on a long backoff (2m, 4m ... 30m).
            consecutiveDragFailures = 0
            flipCooldownRounds += 1
        }
        // At most 1 (launch) or 2 consecutive failed automatic flips, then a restart if budget allows;
        // each automatic step paced by the episode backoff.
        guard manual || (consecutiveDragFailures < Self.flipsBeforeRestart && automaticActionDue) else { return }

        isDragging = true
        let domain = controlCenterDomainPath
        let target = targetBundleID
        // Right after login the live flip has never worked (MenuBarAgent ignores the change), but a
        // MenuBarAgent restart always does: skip straight to it, after a shorter settle.
        let inLaunchWindow = Date() < launchWindowEnds
        let restartFirst = !manual && (restartFirstUntil.map { Date() < $0 } ?? false)
        let settle = manual ? 0 : (restartFirst ? loginSettleDelay : iconSettleDelay)

        workQueue.async { [weak self] in
            // Wait for a restarted MenuBarAgent to come back.
            if let oldPID {
                let deadline = Date().addingTimeInterval(5)
                while Date() < deadline {
                    if let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent").first?.processIdentifier,
                       pid != oldPID { break }
                    Thread.sleep(forTimeInterval: 0.08)
                }
            }

            // Wait for the icon to be visible and settled: same position on 3 consecutive samples,
            // and continuously on screen for `settle` seconds (automatic attempts only).
            var stable: CGRect?
            var prev: CGRect?
            var count = 0
            var firstSeen: Date?
            let deadline = Date().addingTimeInterval((oldPID != nil ? 6 : 1) + settle)
            while Date() < deadline {
                if let f = Self.findVisibleAXVisualSupportIconFrame() {
                    if firstSeen == nil { firstSeen = Date() }
                    if let p = prev, abs(p.midX - f.midX) < 1, abs(p.midY - f.midY) < 1 {
                        count += 1
                        if count >= 2, let firstSeen, Date().timeIntervalSince(firstSeen) >= settle {
                            stable = f; break
                        }
                    } else { count = 0 }
                    prev = f
                } else { prev = nil; count = 0; firstSeen = nil }
                Thread.sleep(forTimeInterval: 0.15)
            }

            var confirmedHidden = false
            if stable != nil {
                Self.noteIconVisible(inLaunchWindow: inLaunchWindow)
            } else if firstSeen == nil {
                // Not on screen at any point while we watched.
                confirmedHidden = Self.noteIconAbsent()
            }

            var removed = false
            var attempted = false
            var restarted = false
            if stable != nil, restartFirst, Self.takeAutomaticRestart() {
                attempted = true
                restarted = true
                let before = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent").first?.processIdentifier
                Self.runProcess("/usr/bin/killall", arguments: ["MenuBarAgent"])
                let pidDeadline = Date().addingTimeInterval(5)
                while Date() < pidDeadline {
                    if let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent").first?.processIdentifier,
                       pid != before { break }
                    Thread.sleep(forTimeInterval: 0.08)
                }
                // Let status items re-register, then confirm the icon stayed away.
                Thread.sleep(forTimeInterval: 2.0)
                let verifyDeadline = Date().addingTimeInterval(2)
                while Date() < verifyDeadline {
                    if Self.findVisibleAXVisualSupportIconFrame() == nil { removed = true; break }
                    Thread.sleep(forTimeInterval: 0.3)
                }
            } else if stable != nil {
                attempted = true
                // Live allowed -> disallowed transition. MenuBarAgent only unregisters the
                // icon's scene when it observes this change while running (no restart, no mouse).
                _ = Self.writeTrackedEntry(domainPath: domain, targetBundleID: target, allowed: true)
                Thread.sleep(forTimeInterval: 1.5)
                _ = Self.writeTrackedEntry(domainPath: domain, targetBundleID: target, allowed: false)
                // Verify the icon actually went away.
                let verifyDeadline = Date().addingTimeInterval(3)
                while Date() < verifyDeadline {
                    Thread.sleep(forTimeInterval: 0.3)
                    if Self.findVisibleAXVisualSupportIconFrame() == nil { removed = true; break }
                }
            }

            // A removal starts the hidden clock; it only counts once the icon stays away.
            if removed { confirmedHidden = Self.noteIconAbsent() }
            let sawHidden = confirmedHidden

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isDragging = false
                if restarted {
                    // One shot: if this didn't work, fall back to the normal flip/escalation path.
                    self.restartFirstUntil = nil
                    self.lastMenuBarRestart = Date()
                }
                if sawHidden {
                    self.resetEpisodePacing()
                } else if attempted && !manual {
                    self.recordAutomaticAction()
                }
                if attempted {
                    self.lastDragAttempt = Date()
                    // A restart starts a fresh pair of flips; a success clears everything.
                    self.consecutiveDragFailures = (removed || restarted) ? 0 : self.consecutiveDragFailures + 1
                    if removed { self.flipCooldownRounds = 0 }
                }
                self.iconCurrentlyVisible = attempted && !removed
            }
        }
    }

    /// Finds AXVisualSupportAgent's menu bar icon and verifies the menu bar is rendered at that coordinate.
    private nonisolated static func findVisibleAXVisualSupportIconFrame() -> CGRect? {
        guard let app = NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.accessibility.AXVisualSupportAgent"
        ).first else {
            return nil
        }

        let axPID = app.processIdentifier
        let appEl = AXUIElementCreateApplication(axPID)
        AXUIElementSetMessagingTimeout(appEl, 0.2)

        var extrasRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, "AXExtrasMenuBar" as CFString, &extrasRef) == .success,
              let extrasRef,
              CFGetTypeID(extrasRef) == AXUIElementGetTypeID() else {
            return nil
        }
        let extrasEl = extrasRef as! AXUIElement

        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(extrasEl, kAXChildrenAttribute as CFString, &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement] else {
            return nil
        }

        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, 0.2)

        for child in children {
            guard let rect = axElementFrame(child), rect.width > 4, rect.height > 4 else {
                continue
            }

            // Confirm the menu bar (MenuBarAgent or AXVisualSupportAgent) is actually hit-testable there.
            var hitEl: AXUIElement?
            let err = AXUIElementCopyElementAtPosition(
                systemWide,
                Float(rect.midX),
                Float(rect.midY),
                &hitEl
            )
            if err == .success, let hitEl {
                var hitPID: pid_t = 0
                if AXUIElementGetPid(hitEl, &hitPID) == .success,
                   hitPID == axPID {
                    return rect
                }
            }
        }
        return nil
    }

    private nonisolated static func axElementFrame(_ element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posRef, let sizeRef,
              CFGetTypeID(posRef) == AXValueGetTypeID(),
              CFGetTypeID(sizeRef) == AXValueGetTypeID() else {
            return nil
        }
        var pos = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(posRef as! AXValue, .cgPoint, &pos)
        AXValueGetValue(sizeRef as! AXValue, .cgSize, &size)
        return CGRect(origin: pos, size: size)
    }

    // MARK: - Observers

    private func installObservers() {
        removeObservers()
        let nc = NSWorkspace.shared.notificationCenter

        workspaceObservers.append(
            nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        self?.ensureHidden(forceRestart: false)
                    }
                }
            }
        )

        workspaceObservers.append(
            nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let bid = app?.bundleIdentifier ?? ""
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if bid == "com.apple.MenuBarAgent" || bid == self.targetBundleID {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                            self.ensureHidden(forceRestart: false)
                        }
                    }
                    if ProtectionOverrideManager.isPrivateAPIAvailable {
                        ProtectionOverrideManager.setLiveActivityHiddenForAllDetected(true)
                    }
                }
            }
        )
    }

    private func removeObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        for obs in workspaceObservers {
            nc.removeObserver(obs)
        }
        workspaceObservers.removeAll()
    }

    // MARK: - Plist Manipulation (background queue)

    private enum ApplyResult {
        case alreadyApplied
        case applied(restarted: Bool)
        case failed(String)
    }

    private nonisolated static func applyIfNeeded(
        domainPath: String,
        targetBundleID: String,
        statusItemKey: String,
        forceRestart: Bool,
        allowRestart: Bool,
        userRequested: Bool
    ) -> ApplyResult {
        var didChange = false

        // Step 1: Ensure NSStatusItem VisibleCC Item-0 is false
        let currentVisible = runProcessOutput(
            "/usr/bin/defaults",
            arguments: ["-currentHost", "read", targetBundleID, statusItemKey]
        )?.trimmingCharacters(in: .whitespacesAndNewlines)

        if currentVisible != "0" {
            let status = runProcess(
                "/usr/bin/defaults",
                arguments: ["-currentHost", "write", targetBundleID, statusItemKey, "-bool", "false"]
            )
            if status != 0 {
                return .failed("Failed to write AXVisualSupportAgent preference (exit \(status)).")
            }
            didChange = true
        }

        // Step 2: Export group.com.apple.controlcenter and inspect trackedApplications
        guard let outerData = runProcessData("/usr/bin/defaults", arguments: ["export", domainPath, "-"]),
              !outerData.isEmpty else {
            return .failed("Could not read group.com.apple.controlcenter (check Full Disk Access).")
        }

        guard let outerObj = try? PropertyListSerialization.propertyList(from: outerData, options: [], format: nil),
              let outerDict = outerObj as? [String: Any] else {
            return .failed("Could not parse group.com.apple.controlcenter plist.")
        }

        var trackedArray: [Any] = []
        if let trackedData = outerDict["trackedApplications"] as? Data {
            if let innerObj = try? PropertyListSerialization.propertyList(from: trackedData, options: [], format: nil),
               let arr = innerObj as? [Any] {
                trackedArray = arr
            } else {
                return .failed("Could not parse trackedApplications binary plist.")
            }
        }

        // Check if targetBundleID is already present with isAllowed == false
        var alreadyDisallowed = false
        var existingIndex: Int?
        var i = 0
        while i + 1 < trackedArray.count {
            if bundleID(fromKey: trackedArray[i]) == targetBundleID {
                existingIndex = i
                if let valDict = trackedArray[i + 1] as? [String: Any],
                   let allowed = valDict["isAllowed"] as? Bool,
                   allowed == false {
                    alreadyDisallowed = true
                }
                break
            }
            i += 2
        }

        if !alreadyDisallowed {
            if let idx = existingIndex {
                trackedArray.remove(at: idx + 1)
                trackedArray.remove(at: idx)
            }

            let keyDict: [String: Any] = ["bundle": ["_0": targetBundleID]]
            let valDict: [String: Any] = [
                "isAllowed": false,
                "location": keyDict,
                "menuItemLocations": [keyDict]
            ]

            trackedArray.insert(valDict, at: 0)
            trackedArray.insert(keyDict, at: 0)

            guard let newTrackedData = try? PropertyListSerialization.data(
                fromPropertyList: trackedArray,
                format: .binary,
                options: 0
            ) else {
                return .failed("Failed to serialize updated trackedApplications plist.")
            }

            let hexString = newTrackedData.map { String(format: "%02x", $0) }.joined()
            let writeStatus = runProcess(
                "/usr/bin/defaults",
                arguments: ["write", domainPath, "trackedApplications", "-data", hexString]
            )
            if writeStatus != 0 {
                return .failed("Failed to write trackedApplications (exit \(writeStatus)).")
            }
            didChange = true
        }

        if didChange || forceRestart {
            if allowRestart && (userRequested || takeAutomaticRestart()) {
                if userRequested { log.notice("User-requested MenuBarAgent restart") }
                runProcess("/usr/bin/killall", arguments: ["MenuBarAgent"])
                return .applied(restarted: true)
            }
            return .applied(restarted: false)
        }

        return .alreadyApplied
    }

    private nonisolated static func readTrackedArray(domainPath: String) -> [Any]? {
        guard let outerData = runProcessData("/usr/bin/defaults", arguments: ["export", domainPath, "-"]),
              let outerDict = (try? PropertyListSerialization.propertyList(from: outerData, options: [], format: nil)) as? [String: Any] else {
            return nil
        }
        guard let trackedData = outerDict["trackedApplications"] as? Data else { return [] }
        return (try? PropertyListSerialization.propertyList(from: trackedData, options: [], format: nil)) as? [Any]
    }

    private nonisolated static func readTrackedAllowed(domainPath: String, targetBundleID: String) -> Bool? {
        guard let arr = readTrackedArray(domainPath: domainPath) else { return nil }
        var i = 0
        while i + 1 < arr.count {
            if bundleID(fromKey: arr[i]) == targetBundleID {
                return (arr[i + 1] as? [String: Any])?["isAllowed"] as? Bool
            }
            i += 2
        }
        return nil
    }

    /// Writes (replacing any existing) the trackedApplications entry for the target with the given isAllowed.
    private nonisolated static func writeTrackedEntry(domainPath: String, targetBundleID: String, allowed: Bool) -> Bool {
        guard var arr = readTrackedArray(domainPath: domainPath) else { return false }
        var i = 0
        while i + 1 < arr.count {
            if bundleID(fromKey: arr[i]) == targetBundleID {
                arr.remove(at: i + 1); arr.remove(at: i)
                break
            }
            i += 2
        }
        let keyDict: [String: Any] = ["bundle": ["_0": targetBundleID]]
        arr.insert(["isAllowed": allowed, "location": keyDict, "menuItemLocations": [keyDict]] as [String: Any], at: 0)
        arr.insert(keyDict, at: 0)
        guard let data = try? PropertyListSerialization.data(fromPropertyList: arr, format: .binary, options: 0) else { return false }
        let hex = data.map { String(format: "%02x", $0) }.joined()
        return runProcess("/usr/bin/defaults", arguments: ["write", domainPath, "trackedApplications", "-data", hex]) == 0
    }

    private nonisolated static func removeFromTrackedApplications(
        domainPath: String,
        targetBundleID: String
    ) -> Bool {
        guard let outerData = runProcessData("/usr/bin/defaults", arguments: ["export", domainPath, "-"]),
              !outerData.isEmpty,
              let outerObj = try? PropertyListSerialization.propertyList(from: outerData, options: [], format: nil),
              let outerDict = outerObj as? [String: Any],
              let trackedData = outerDict["trackedApplications"] as? Data,
              let innerObj = try? PropertyListSerialization.propertyList(from: trackedData, options: [], format: nil),
              var trackedArray = innerObj as? [Any] else {
            return false
        }

        var removed = false
        var i = 0
        while i + 1 < trackedArray.count {
            if bundleID(fromKey: trackedArray[i]) == targetBundleID {
                trackedArray.remove(at: i + 1)
                trackedArray.remove(at: i)
                removed = true
                break
            }
            i += 2
        }

        guard removed,
              let newTrackedData = try? PropertyListSerialization.data(
                fromPropertyList: trackedArray,
                format: .binary,
                options: 0
              ) else {
            return false
        }

        let hexString = newTrackedData.map { String(format: "%02x", $0) }.joined()
        return runProcess(
            "/usr/bin/defaults",
            arguments: ["write", domainPath, "trackedApplications", "-data", hexString]
        ) == 0
    }

    private nonisolated static func bundleID(fromKey key: Any) -> String? {
        guard let dict = key as? [String: Any],
              let bundle = dict["bundle"] as? [String: Any],
              let id = bundle["_0"] as? String else {
            return nil
        }
        return id
    }

    // MARK: - Subprocess Helpers

    @discardableResult
    private nonisolated static func runProcess(_ path: String, arguments: [String]) -> Int32 {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = arguments
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            return proc.terminationStatus
        } catch {
            return -1
        }
    }

    private nonisolated static func runProcessData(_ path: String, arguments: [String]) -> Data? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = arguments
        let outPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            return proc.terminationStatus == 0 ? data : nil
        } catch {
            return nil
        }
    }

    private nonisolated static func runProcessOutput(_ path: String, arguments: [String]) -> String? {
        guard let data = runProcessData(path, arguments: arguments) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
