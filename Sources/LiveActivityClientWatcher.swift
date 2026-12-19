import Foundation
import notify
import os

/// Watches for Protection Override client changes so Disbar doesn't wait for the 15 s fallback
/// timer when macOS publishes a client late in `DisplayInUseState` or registers a new event tap.
@MainActor
final class LiveActivityClientWatcher {
    private static let log = Logger(subsystem: "com.stuible.Disbar", category: "liveActivity")

    private let domainName: String
    private let onClientStateChanged: @MainActor () -> Void
    private let onEventTapAdded: @MainActor () -> Void

    private var isRunning = false
    private var kvoObserver: DisplayInUseStateObserver?
    private var eventTapToken: Int32 = NOTIFY_TOKEN_INVALID
    private var lastSeenClientIDs: Set<String>?

    init(
        domainName: String = ProtectionOverrideManager.universalAccessDomainName,
        onClientStateChanged: @escaping @MainActor () -> Void,
        onEventTapAdded: @escaping @MainActor () -> Void
    ) {
        self.domainName = domainName
        self.onClientStateChanged = onClientStateChanged
        self.onEventTapAdded = onEventTapAdded
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        installKVO()
        installEventTapNotification()
    }

    func stop() {
        isRunning = false
        kvoObserver?.invalidate()
        kvoObserver = nil

        if eventTapToken != NOTIFY_TOKEN_INVALID {
            notify_cancel(eventTapToken)
            eventTapToken = NOTIFY_TOKEN_INVALID
        }
    }

    isolated deinit { stop() }

    private func installKVO() {
        guard kvoObserver == nil, let defaults = UserDefaults(suiteName: domainName) else { return }
        lastSeenClientIDs = Self.clientIDs(in: defaults.data(forKey: "DisplayInUseState"))
        kvoObserver = DisplayInUseStateObserver(defaults: defaults) { [weak self] stateData in
            Task { @MainActor [weak self] in
                guard let self, self.isRunning else { return }
                let ids = Self.clientIDs(in: stateData)
                // Ignore timestamp-only DisplayInUseState updates (macOS refreshes lastAssertedTime
                // every few seconds while an app is active). Fire if the client set changed or if
                // the payload format is unrecognized.
                if let ids, ids == self.lastSeenClientIDs { return }
                self.lastSeenClientIDs = ids
                Self.log.notice("DisplayInUseState client set changed (KVO): \(ids?.count ?? -1) client(s)")
                self.onClientStateChanged()
            }
        }
    }

    static func clientIDs(in stateData: Data?) -> Set<String>? {
        guard let stateData,
              let plist = try? PropertyListSerialization.propertyList(from: stateData, options: [], format: nil) as? [String: Any],
              let entries = plist["clients"] as? [[String: Any]] else {
            return nil
        }
        var ids = Set<String>()
        for entry in entries {
            if let client = entry["client"] as? [String: Any],
               let key = client["identityKey"] as? String {
                ids.insert(key)
            }
        }
        return ids
    }

    private func installEventTapNotification() {
        guard eventTapToken == NOTIFY_TOKEN_INVALID else { return }
        var token: Int32 = NOTIFY_TOKEN_INVALID
        let status = notify_register_dispatch(
            "com.apple.coregraphics.eventTapAdded",
            &token,
            .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isRunning else { return }
                Self.log.debug("Received com.apple.coregraphics.eventTapAdded")
                self.onEventTapAdded()
            }
        }
        if status == NOTIFY_STATUS_OK {
            eventTapToken = token
        }
    }
}

/// Bridges KVO on `UserDefaults` for `DisplayInUseState`, passing the new `Data?` directly so
/// callers avoid re-allocating `UserDefaults` or re-reading preferences on every tick.
private final class DisplayInUseStateObserver: NSObject, @unchecked Sendable {
    private static let keyPath = "DisplayInUseState"
    private let defaults: UserDefaults
    private let onChange: @Sendable (Data?) -> Void
    private let active = OSAllocatedUnfairLock(initialState: true)
    private var context = 0

    init(defaults: UserDefaults, onChange: @escaping @Sendable (Data?) -> Void) {
        self.defaults = defaults
        self.onChange = onChange
        super.init()
        defaults.addObserver(self, forKeyPath: Self.keyPath, options: [.new], context: &context)
    }

    func invalidate() {
        let shouldRemove = active.withLock { isActive -> Bool in
            defer { isActive = false }
            return isActive
        }
        guard shouldRemove else { return }
        defaults.removeObserver(self, forKeyPath: Self.keyPath, context: &context)
    }

    deinit {
        invalidate()
    }

    override func observeValue(
        forKeyPath keyPath: String?,
        of object: Any?,
        change: [NSKeyValueChangeKey: Any]?,
        context: UnsafeMutableRawPointer?
    ) {
        guard context == &self.context else {
            super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
            return
        }
        onChange(change?[.newKey] as? Data)
    }
}
