import AppKit
import ApplicationServices
import Observation
import UniformTypeIdentifiers

/// Everything the Disbar window shows, kept fresh while the window is open.
@MainActor
@Observable
final class AppModel {
    private(set) var clients: [DetectedClient] = [] {
        didSet { extendListOrder() }
    }
    /// The Selected Apps order, kept while the window is open so rows don't move under the pointer
    /// as apps use Protection Override. Apps that show up meanwhile go last.
    @ObservationIgnored private var listOrder: [String: Int] = [:]
    /// Pending optimistic switch writes, so an earlier background snapshot doesn't flip a switch back.
    @ObservationIgnored private var pendingHidden: [String: (hidden: Bool, token: UInt64)] = [:]
    @ObservationIgnored private var writeToken: UInt64 = 0
    @ObservationIgnored private var iconCache: [String: NSImage] = [:]
    private(set) var mode = ProtectionOverrideManager.mode
    private(set) var showsMenuBarIcon = !MenuBarHidingManager.shared.hidesMenuBarIcon
    private(set) var openAtLogin = LoginItemManager.isEnabled
    private(set) var loginNeedsApproval = LoginItemManager.needsApproval
    private(set) var controlCenterAccess = FileAccess.controlCenterReadable()
    /// Starts as a guess (one grant usually comes with the other), replaced by the real check in refresh().
    private(set) var preferencesAccess = FileAccess.controlCenterReadable()
    private(set) var protectionOverrideAllowed = AXIsProcessTrusted()
    private(set) var menuBarError: String?
    private(set) var isUnsupported = false
    private(set) var removedClients = ProtectionOverrideManager.removedClients

    var hideNewApps = UserDefaults.standard.bool(forKey: ProtectionOverrideManager.hideNewAppsKey) {
        didSet {
            UserDefaults.standard.set(hideNewApps, forKey: ProtectionOverrideManager.hideNewAppsKey)
        }
    }

    // MARK: - Derived state

    enum Access { case full, partial, none }

    var access: Access {
        switch (controlCenterAccess, preferencesAccess) {
        case (true, true): .full
        case (false, false): .none
        default: .partial
        }
    }

    var hasAnyAccess: Bool { access != .none }

    /// Whether Live Activity hiding is both selected and supported on this macOS.
    var hidesLiveActivity: Bool {
        mode.hides && ProtectionOverrideManager.isPrivateAPIAvailable
    }

    /// Whether Disbar hides at least one supported indicator, so it keeps running after closing the window.
    var wantsAnyHiding: Bool {
        hidesLiveActivity || !showsMenuBarIcon
    }

    func icon(for client: DetectedClient) -> NSImage {
        let key = client.bundlePath ?? client.id
        if let cached = iconCache[key] { return cached }
        let workspace = NSWorkspace.shared
        let image: NSImage
        if let path = client.bundlePath {
            image = workspace.icon(forFile: path)
        } else if client.id.hasPrefix("/") {
            image = workspace.icon(forFile: client.id)
        } else if let url = workspace.urlForApplication(withBundleIdentifier: client.id) {
            image = workspace.icon(forFile: url.path)
        } else {
            image = workspace.icon(for: .application)
        }
        iconCache[key] = image
        return image
    }

    /// Apps in the Selected Apps list: everything that uses Protection Override, except Disbar and
    /// apps removed with the minus button, most recently used first as of when the window opened.
    var listedClients: [DetectedClient] {
        let me = Bundle.main.bundleIdentifier
        return clients
            .filter { $0.id != me && !removedClients.contains($0.id) }
            .sorted { (listOrder[$0.id] ?? .max) < (listOrder[$1.id] ?? .max) }
    }

    private func extendListOrder() {
        let newClients = clients
            .filter { listOrder[$0.id] == nil }
            .sorted { ($0.lastUsed ?? .distantPast, $1.displayName) > ($1.lastUsed ?? .distantPast, $0.displayName) }
        for client in newClients { listOrder[client.id] = listOrder.count }
    }

    /// Called when the window closes, so the next time it opens the list is sorted by recent use again.
    func resetListOrder() {
        listOrder = [:]
        extendListOrder()
    }

    var hiddenCount: Int { listedClients.filter(\.isLiveActivityHidden).count }

    // MARK: - Actions

    func completeOnboarding() {
        MenuBarHidingManager.shared.hasCompletedOnboarding = true
        AccessRelauncher.consumeResume()
        AccessRelauncher.disarm()
        MenuBarHidingManager.shared.startIfActive()
    }

    func retryMenuBarAction() {
        if showsMenuBarIcon {
            MenuBarHidingManager.shared.hidesMenuBarIcon = false
        } else {
            ControlCenterMenuBarHider.shared.ensureHidden(forceRestart: true)
        }
    }

    func setMode(_ newMode: LiveActivityMode) {
        if mode != newMode { mode = newMode }
        ProtectionOverrideManager.setModeInBackground(newMode) { [weak self] clients in
            guard let self else { return }
            self.applyClients(clients)
            let updatedMode = ProtectionOverrideManager.mode
            if self.mode != updatedMode { self.mode = updatedMode }
            let removed = ProtectionOverrideManager.removedClients
            if self.removedClients != removed { self.removedClients = removed }
            if newMode.hides {
                MenuBarHidingManager.shared.startExpectingIcon()
            } else {
                MenuBarHidingManager.shared.startIfActive()
            }
        }
        let removed = ProtectionOverrideManager.removedClients
        if removedClients != removed { removedClients = removed }
    }

    func setShowsMenuBarIcon(_ shows: Bool) {
        if showsMenuBarIcon != shows { showsMenuBarIcon = shows }
        MenuBarHidingManager.shared.hidesMenuBarIcon = !shows
    }

    func setOpenAtLogin(_ enabled: Bool) {
        LoginItemManager.setEnabled(enabled)
        let status = LoginItemManager.status
        let isEnabled = status == .enabled
        let needsApproval = status == .requiresApproval
        if openAtLogin != isEnabled { openAtLogin = isEnabled }
        if loginNeedsApproval != needsApproval { loginNeedsApproval = needsApproval }
    }

    func setHidden(_ hidden: Bool, for client: DetectedClient) {
        writeToken &+= 1
        let token = writeToken
        pendingHidden[client.id] = (hidden, token)
        if let index = clients.firstIndex(where: { $0.id == client.id }),
           clients[index].isLiveActivityHidden != hidden {
            clients[index].isLiveActivityHidden = hidden
        }
        ProtectionOverrideManager.setHiddenInBackground(hidden, forClients: [client.id]) { [weak self] fetched in
            guard let self else { return }
            if self.pendingHidden[client.id]?.token == token {
                self.pendingHidden.removeValue(forKey: client.id)
            }
            self.applyClients(fetched)
            if hidden { MenuBarHidingManager.shared.startExpectingIcon() }
        }
    }

    /// The plus button: choose an app whose Live Activity should be hidden.
    func addApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.prompt = "Add"
        panel.message = "Choose an app whose Live Activity Disbar should hide."
        guard panel.runModal() == .OK, let url = panel.url,
              let bundleID = Bundle(url: url)?.bundleIdentifier else { return }
        ProtectionOverrideManager.addInBackground(clientID: bundleID) { [weak self] fetched in
            guard let self else { return }
            self.applyClients(fetched)
            let removed = ProtectionOverrideManager.removedClients
            if self.removedClients != removed { self.removedClients = removed }
        }
    }

    /// The minus button: take an app off the list and show its Live Activity again.
    func remove(_ client: DetectedClient) {
        ProtectionOverrideManager.removeInBackground(clientID: client.id) { [weak self] fetched in
            guard let self else { return }
            self.applyClients(fetched)
            let removed = ProtectionOverrideManager.removedClients
            if self.removedClients != removed { self.removedClients = removed }
        }
    }

    private func applyClients(_ fetched: [DetectedClient]) {
        let merged: [DetectedClient]
        if pendingHidden.isEmpty {
            merged = fetched
        } else {
            merged = fetched.map { client in
                guard let pending = pendingHidden[client.id] else { return client }
                var copy = client
                copy.isLiveActivityHidden = pending.hidden
                return copy
            }
        }
        if clients != merged { clients = merged }
    }

    /// The locations Disbar can't use yet.
    var missingAccess: [FileAccess.Location] {
        var missing: [FileAccess.Location] = []
        if !controlCenterAccess { missing.append(.controlCenter) }
        if !preferencesAccess { missing.append(.universalAccess) }
        return missing
    }

    /// Asks for each missing location in an Open panel, then checks again right away.
    func allowAccess(_ locations: [FileAccess.Location]? = nil) {
        FileAccess.request(locations ?? missingAccess)
        Task { await refreshAccess(maxAge: 0) }
    }

    // MARK: - Refreshing

    func refresh() {
        ProtectionOverrideManager.loadDetectedClients { [weak self] clients in
            guard let self else { return }
            self.applyClients(clients)
            let removed = ProtectionOverrideManager.removedClients
            if self.removedClients != removed { self.removedClients = removed }
        }
        let currentMode = ProtectionOverrideManager.mode
        if mode != currentMode { mode = currentMode }
        let showsIcon = !MenuBarHidingManager.shared.hidesMenuBarIcon
        if showsMenuBarIcon != showsIcon { showsMenuBarIcon = showsIcon }
        let loginStatus = LoginItemManager.status
        let isEnabled = loginStatus == .enabled
        if openAtLogin != isEnabled { openAtLogin = isEnabled }
        let needsApproval = loginStatus == .requiresApproval
        if loginNeedsApproval != needsApproval { loginNeedsApproval = needsApproval }
        let allowed = AXIsProcessTrusted()
        if protectionOverrideAllowed != allowed { protectionOverrideAllowed = allowed }
        let error = MenuBarHidingManager.shared.statusError
        if menuBarError != error { menuBarError = error }
        let unsupported = ControlCenterMenuBarHider.shared.isUnsupported
        if isUnsupported != unsupported { isUnsupported = unsupported }
        Task { await refreshAccess() }
    }

    private func refreshAccess(maxAge: TimeInterval? = nil) async {
        // The Preferences check writes a throwaway key, so repeat it often only while access is missing.
        let maxAge = maxAge ?? (preferencesAccess ? 30 : 3)
        let (controlCenter, preferences) = await Task.detached(priority: .utility) {
            (FileAccess.controlCenterReadable(), FileAccess.preferencesWritable(maxAge: maxAge))
        }.value
        let gained = (controlCenter && !controlCenterAccess) || (preferences && !preferencesAccess)
        if controlCenterAccess != controlCenter { controlCenterAccess = controlCenter }
        if preferencesAccess != preferences { preferencesAccess = preferences }
        // Access was just granted: apply right away, no Quit & Reopen needed.
        if gained { MenuBarHidingManager.shared.startIfActive() }
        if gained && controlCenter && preferences {
            NotificationCenter.default.post(name: .disbarAccessGranted, object: nil)
        }
    }

    /// Polls while the window is open, so granting access shows up right away.
    func monitor() async {
        refresh()
        var tick = 0
        while (try? await Task.sleep(for: .seconds(1))) != nil {
            tick += 1
            let allowed = AXIsProcessTrusted()
            if protectionOverrideAllowed != allowed { protectionOverrideAllowed = allowed }
            let error = MenuBarHidingManager.shared.statusError
            if menuBarError != error { menuBarError = error }
            let unsupported = ControlCenterMenuBarHider.shared.isUnsupported
            if isUnsupported != unsupported { isUnsupported = unsupported }
            if tick.isMultiple(of: 3) { refresh() }
        }
    }
}
