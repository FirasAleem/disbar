import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import QuartzCore
import ScreenCaptureKit

enum CoverStyle: String, CaseIterable, Identifiable {
    case underneath = "underneath"
    case customColor = "customColor"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .underneath: return "Render Underneath (Exact)"
        case .customColor: return "Picked Color (No Screen Recording)"
        }
    }
}

/// Tracks the AXVisualSupportAgent menu bar item via Accessibility API and renders an opaque
/// cover panel directly above it on EVERY connected display (layer 26, above MenuBarAgent's
/// layer 24 and below popup menus at layer 101).
@MainActor
final class MenuBarCoverController {
    static let shared = MenuBarCoverController()

    private let agentBundleID = "com.apple.accessibility.AXVisualSupportAgent"

    private struct DisplayOverlay {
        let panel: NSPanel
        let view: CoverPatchView
        var localRect: CGRect = .zero
        var scale: CGFloat = 2.0
        var maxFPS: Int = 60
        var cachedFilter: SCContentFilter?
        var lastFilterRefresh: Date = .distantPast
        var lastPixelHash: UInt64 = 0
    }

    private var overlaysByDisplay: [CGDirectDisplayID: DisplayOverlay] = [:]
    private var capturingDisplays: Set<CGDirectDisplayID> = []
    private var refreshingFilters = false

    private var layoutTimer: Timer?
    private var captureTimer: Timer?
    private var currentCaptureInterval: TimeInterval = 0
    private var burstUntil: Date = .distantPast
    private var observers: [NSObjectProtocol] = []
    private var eventMonitor: Any?

    private let idleInterval: TimeInterval = 0.25 // 4 Hz when static (~0% CPU)
    private let burstHoldDuration: TimeInterval = 1.0

    var isEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "coverMenuBarIconEnabled")
            if isEnabled {
                start()
            } else {
                stop()
            }
        }
    }

    var style: CoverStyle = .underneath {
        didSet {
            UserDefaults.standard.set(style.rawValue, forKey: "coverMenuBarStyle")
            updateOverlays()
        }
    }

    var customColor: NSColor = NSColor(srgbRed: 0.05, green: 0.05, blue: 0.52, alpha: 1.0) {
        didSet {
            if let srgb = customColor.usingColorSpace(.sRGB) {
                let comps = [srgb.redComponent, srgb.greenComponent, srgb.blueComponent, srgb.alphaComponent]
                UserDefaults.standard.set(comps, forKey: "coverMenuBarCustomColor")
            }
            updateOverlays()
        }
    }

    private init() {
        self.isEnabled = UserDefaults.standard.bool(forKey: "coverMenuBarIconEnabled")
        if let raw = UserDefaults.standard.string(forKey: "coverMenuBarStyle"),
           let saved = CoverStyle(rawValue: raw) {
            self.style = saved
        }
        if let comps = UserDefaults.standard.array(forKey: "coverMenuBarCustomColor") as? [Double],
           comps.count == 4 {
            self.customColor = NSColor(srgbRed: comps[0], green: comps[1], blue: comps[2], alpha: comps[3])
        }
    }

    func start() {
        guard isEnabled else { return }

        if let bundleID = Bundle.main.bundleIdentifier, ProtectionOverrideManager.isPrivateAPIAvailable {
            ProtectionOverrideManager.setLiveActivityHidden(true, forClient: bundleID)
        }

        pinAgentStatusItemPreferenceToFarLeft()
        registerObservers()
        updateOverlays()
        refreshCachedFilters()

        // Track icon position / screen layout at 5Hz (lightweight Accessibility query)
        layoutTimer?.invalidate()
        let lt = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateOverlays()
            }
        }
        RunLoop.main.add(lt, forMode: .common)
        layoutTimer = lt

        // Adaptive capture timer: 4 Hz when idle, ramps up to native display max (60-120 Hz)
        // immediately on gestures, space/app changes, or any detected pixel change.
        triggerBurst()
    }

    func stop() {
        layoutTimer?.invalidate()
        layoutTimer = nil
        captureTimer?.invalidate()
        captureTimer = nil
        currentCaptureInterval = 0
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        observers.removeAll()
        hideAllPanels()
    }

    private var burstInterval: TimeInterval {
        let maxDisplayFPS = overlaysByDisplay.values.map(\.maxFPS).max()
            ?? NSScreen.screens.map(\.maximumFramesPerSecond).max()
            ?? 60
        let clampedFPS = max(60, min(120, maxDisplayFPS))
        return 1.0 / Double(clampedFPS)
    }

    private func triggerBurst() {
        guard isEnabled, style == .underneath else { return }
        burstUntil = Date().addingTimeInterval(burstHoldDuration)
        scheduleCaptureTimer(interval: burstInterval)
        captureAllDisplaysTick()
    }

    private func scheduleCaptureTimer(interval: TimeInterval) {
        if abs(currentCaptureInterval - interval) < 0.001, captureTimer != nil {
            return
        }
        captureTimer?.invalidate()
        currentCaptureInterval = interval
        let ct = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.captureAllDisplaysTick()
            }
        }
        RunLoop.main.add(ct, forMode: .common)
        captureTimer = ct
    }

    func pinAgentStatusItemPreferenceToFarLeft() {
        let domain = agentBundleID as CFString
        let key = "NSStatusItem Preferred Position Item-0" as CFString
        CFPreferencesSetValue(key, 99999.0 as CFNumber, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    /// Uses macOS's native NSColorSampler eyedropper (zero Screen Recording permission needed).
    func pickColorFromMenuBar(completion: @escaping @MainActor (NSColor?) -> Void) {
        let sampler = NSColorSampler()
        sampler.show { [weak self] selected in
            Task { @MainActor in
                guard let self else { return }
                if let selected {
                    self.customColor = selected
                    self.style = .customColor
                }
                completion(selected)
            }
        }
    }

    @discardableResult
    func dragAgentIconToFarLeft() -> Bool {
        pinAgentStatusItemPreferenceToFarLeft()
        guard AXIsProcessTrusted(), let iconRect = findAgentMenuBarItemQuartzFrame() else {
            return false
        }

        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let iconMidX = iconRect.midX
        let iconMidY = iconRect.midY

        let matchingScreen = NSScreen.screens.first { screen in
            let qTop = primaryHeight - screen.frame.maxY
            let qRect = CGRect(x: screen.frame.minX, y: qTop, width: screen.frame.width, height: screen.frame.height)
            return qRect.contains(CGPoint(x: iconMidX, y: iconMidY))
        } ?? NSScreen.main

        guard let screen = matchingScreen else { return false }

        let targetX = screen.frame.minX + screen.frame.width * 0.52
        guard iconMidX > targetX + 10 else {
            return true
        }

        hideAllPanels()

        let startPt = CGPoint(x: iconMidX, y: iconMidY)
        let endPt = CGPoint(x: targetX, y: iconMidY)
        let savedCursor = CGEvent(source: nil)?.location

        let source = CGEventSource(stateID: .hidSystemState)
        if let move = CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: startPt, mouseButton: .left) {
            move.post(tap: .cghidEventTap)
        }
        usleep(25_000)

        if let down = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: startPt, mouseButton: .left) {
            down.flags = .maskCommand
            down.post(tap: .cghidEventTap)
        }
        usleep(40_000)

        let steps = 10
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let pt = CGPoint(x: startPt.x + (endPt.x - startPt.x) * t, y: startPt.y)
            if let drag = CGEvent(mouseEventSource: source, mouseType: .leftMouseDragged, mouseCursorPosition: pt, mouseButton: .left) {
                drag.flags = .maskCommand
                drag.post(tap: .cghidEventTap)
            }
            usleep(12_000)
        }

        if let up = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: endPt, mouseButton: .left) {
            up.flags = .maskCommand
            up.post(tap: .cghidEventTap)
        }
        usleep(25_000)

        if let saved = savedCursor,
           let restore = CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: saved, mouseButton: .left) {
            restore.post(tap: .cghidEventTap)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.updateOverlays()
            self?.refreshCachedFilters()
        }
        return true
    }

    func findAgentMenuBarItemQuartzFrame() -> CGRect? {
        guard AXIsProcessTrusted() else { return nil }
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: agentBundleID).first else {
            return nil
        }

        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var extrasBarRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, "AXExtrasMenuBar" as CFString, &extrasBarRef) == .success,
              let extrasBar = extrasBarRef else {
            return nil
        }

        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(extrasBar as! AXUIElement, kAXChildrenAttribute as CFString, &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement],
              !children.isEmpty else {
            return nil
        }

        var fallbackRect: CGRect?
        for child in children {
            var posRef: CFTypeRef?
            var sizeRef: CFTypeRef?
            var descRef: CFTypeRef?
            AXUIElementCopyAttributeValue(child, kAXPositionAttribute as CFString, &posRef)
            AXUIElementCopyAttributeValue(child, kAXSizeAttribute as CFString, &sizeRef)
            AXUIElementCopyAttributeValue(child, kAXDescriptionAttribute as CFString, &descRef)

            var pt = CGPoint.zero
            var sz = CGSize.zero
            if let p = posRef { AXValueGetValue(p as! AXValue, .cgPoint, &pt) }
            if let s = sizeRef { AXValueGetValue(s as! AXValue, .cgSize, &sz) }
            guard sz.width > 1, sz.height > 1 else { continue }

            let rect = CGRect(origin: pt, size: sz)
            if let desc = descRef as? String, desc.localizedCaseInsensitiveContains("Protection Override") {
                return rect
            }
            if fallbackRect == nil {
                fallbackRect = rect
            }
        }
        return fallbackRect
    }

    private func hideAllPanels() {
        for overlay in overlaysByDisplay.values {
            overlay.panel.orderOut(nil)
        }
    }

    private func getOrCreateOverlay(for displayID: CGDirectDisplayID) -> DisplayOverlay {
        if let existing = overlaysByDisplay[displayID] {
            return existing
        }

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 32, height: 30),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = true
        p.backgroundColor = .clear
        p.hasShadow = false
        // Layer 26: above MenuBarAgent (24) and status bar (25), below popup menus (101)
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        p.hidesOnDeactivate = false
        p.ignoresMouseEvents = false

        let view = CoverPatchView(frame: p.contentRect(forFrameRect: p.frame))
        view.autoresizingMask = [.width, .height]
        p.contentView = view

        let created = DisplayOverlay(panel: p, view: view)
        overlaysByDisplay[displayID] = created
        return created
    }

    private func registerObservers() {
        guard observers.isEmpty else { return }
        let nc = NotificationCenter.default
        let wnc = NSWorkspace.shared.notificationCenter

        observers.append(nc.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.updateOverlays()
                self?.refreshCachedFilters()
                self?.triggerBurst()
            }
        })

        let workspaceEvents: [NSNotification.Name] = [
            NSWorkspace.activeSpaceDidChangeNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didDeactivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification
        ]
        for name in workspaceEvents {
            observers.append(wnc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.updateOverlays()
                    if name == NSWorkspace.activeSpaceDidChangeNotification {
                        self?.refreshCachedFilters()
                    }
                    self?.triggerBurst()
                }
            })
        }

        // Proactively enter native-Hz burst on trackpad gestures (Show Desktop / Mission Control)
        // and window drags — no Input Monitoring permission required.
        if eventMonitor == nil {
            eventMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.gesture, .magnify, .swipe, .leftMouseDragged]
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.triggerBurst()
                }
            }
        }
    }

    private func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    private func updateOverlays() {
        guard isEnabled else { return }
        guard let axRect = findAgentMenuBarItemQuartzFrame() else {
            hideAllPanels()
            return
        }

        let screens = NSScreen.screens
        guard let primaryHeight = screens.first?.frame.height else {
            hideAllPanels()
            return
        }

        let activeScreen = screens.first { screen in
            let qTop = primaryHeight - screen.frame.maxY
            let qRect = CGRect(x: screen.frame.minX, y: qTop, width: screen.frame.width, height: screen.frame.height)
            return qRect.contains(CGPoint(x: axRect.midX, y: axRect.midY))
        } ?? NSScreen.main

        guard let activeScreen else {
            hideAllPanels()
            return
        }

        let rightOffset = activeScreen.frame.maxX - axRect.maxX
        let activeInferredBarHeight = activeScreen.frame.maxY - activeScreen.visibleFrame.maxY
        let defaultBarHeight = activeInferredBarHeight >= 20 ? activeInferredBarHeight : max(axRect.height + axRect.origin.y * 2, 24)

        let currentDisplayIDs = Set(screens.compactMap { displayID(for: $0) })
        for (id, overlay) in overlaysByDisplay where !currentDisplayIDs.contains(id) {
            overlay.panel.orderOut(nil)
            overlaysByDisplay.removeValue(forKey: id)
        }

        // Keep the right edge inset so we never clip the adjacent icon's hover pill;
        // axRect (~36.5pt) already has ~7pt of empty margin on each side of the glyph.
        let insetRight: CGFloat = 5
        let coverWidth = max(16, ceil(axRect.width - insetRight))

        var needsFilterRefresh = false
        let now = Date()

        for screen in screens {
            guard let id = displayID(for: screen) else { continue }
            var overlay = getOrCreateOverlay(for: id)

            let screenInferredBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
            let barHeight = screenInferredBarHeight >= 20 ? screenInferredBarHeight : defaultBarHeight

            let iconXOnScreen = screen.frame.maxX - rightOffset - axRect.width
            let coverX = floor(iconXOnScreen)
            let coverCocoaY = screen.frame.maxY - barHeight
            let desiredFrame = NSRect(x: coverX, y: coverCocoaY, width: coverWidth, height: barHeight)

            if overlay.panel.frame != desiredFrame {
                overlay.panel.setFrame(desiredFrame, display: false)
            }

            overlay.localRect = CGRect(x: coverX - screen.frame.minX, y: 0, width: coverWidth, height: barHeight)
            overlay.scale = screen.backingScaleFactor
            overlay.maxFPS = max(60, screen.maximumFramesPerSecond)
            if overlay.cachedFilter == nil || now.timeIntervalSince(overlay.lastFilterRefresh) > 3.0 {
                needsFilterRefresh = true
            }
            overlaysByDisplay[id] = overlay

            if style == .customColor {
                overlay.view.setSolidColor(customColor)
            }

            if !overlay.panel.isVisible {
                overlay.panel.orderFrontRegardless()
            }
        }

        if style == .underneath && needsFilterRefresh {
            refreshCachedFilters()
        }
    }

    /// Rebuilds the cached SCContentFilter for each display (excluding MenuBarAgent,
    /// AXVisualSupportAgent, layer >= 24 windows, and our own overlays).
    private func refreshCachedFilters() {
        guard isEnabled, style == .underneath, !refreshingFilters else { return }
        refreshingFilters = true
        let myPID = ProcessInfo.processInfo.processIdentifier

        Task { [weak self] in
            defer { self?.refreshingFilters = false }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                let excluded = content.windows.filter { win in
                    let bid = win.owningApplication?.bundleIdentifier ?? ""
                    let pid = win.owningApplication?.processID ?? 0
                    if pid == myPID { return true }
                    if bid == "com.apple.MenuBarAgent" { return true }
                    if bid == "com.apple.accessibility.AXVisualSupportAgent" { return true }
                    if win.windowLayer >= 24 { return true }
                    return false
                }

                guard let self else { return }
                let now = Date()
                for scDisplay in content.displays {
                    guard var overlay = self.overlaysByDisplay[scDisplay.displayID] else { continue }
                    overlay.cachedFilter = SCContentFilter(display: scDisplay, excludingWindows: excluded)
                    overlay.lastFilterRefresh = now
                    self.overlaysByDisplay[scDisplay.displayID] = overlay
                }
            } catch {
                // Screen Recording permission not yet granted
            }
        }
    }

    /// Adaptive capture tick: runs at native screen max (60-120 Hz) during burst,
    /// then drops to 4 Hz idle when pixels stop changing.
    private func captureAllDisplaysTick() {
        guard isEnabled, style == .underneath else { return }

        if Date() > burstUntil && currentCaptureInterval < idleInterval - 0.001 {
            scheduleCaptureTimer(interval: idleInterval)
        }

        for (displayID, overlay) in overlaysByDisplay {
            guard overlay.panel.isVisible,
                  let filter = overlay.cachedFilter,
                  !overlay.localRect.isEmpty,
                  !capturingDisplays.contains(displayID) else {
                continue
            }

            let cfg = SCStreamConfiguration()
            cfg.sourceRect = overlay.localRect
            cfg.width = max(1, Int(ceil(overlay.localRect.width * overlay.scale)))
            cfg.height = max(1, Int(ceil(overlay.localRect.height * overlay.scale)))
            cfg.showsCursor = false

            capturingDisplays.insert(displayID)
            Task { [weak self] in
                defer { self?.capturingDisplays.remove(displayID) }
                do {
                    let img = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
                    let hash = Self.fastPixelHash(img)
                    guard let self, self.style == .underneath,
                          var current = self.overlaysByDisplay[displayID] else { return }

                    if hash != current.lastPixelHash {
                        current.lastPixelHash = hash
                        self.overlaysByDisplay[displayID] = current
                        current.view.setImage(img)
                        // Pixels changed — keep running at native screen max refresh rate
                        self.burstUntil = Date().addingTimeInterval(self.burstHoldDuration)
                        self.scheduleCaptureTimer(interval: self.burstInterval)
                    }
                } catch {
                    if let self, var current = self.overlaysByDisplay[displayID] {
                        current.cachedFilter = nil
                        self.overlaysByDisplay[displayID] = current
                    }
                }
            }
        }
    }

    /// Ultra-fast sampled FNV-1a hash of CGImage bytes so unchanged idle frames skip layer uploads.
    nonisolated private static func fastPixelHash(_ image: CGImage) -> UInt64 {
        guard let data = image.dataProvider?.data,
              let ptr = CFDataGetBytePtr(data) else {
            return UInt64.random(in: 1...UInt64.max)
        }
        let len = CFDataGetLength(data)
        guard len > 0 else { return 0 }
        var hash: UInt64 = 14695981039346656037
        let strideStep = max(4, len / 64)
        var i = 0
        while i < len {
            hash ^= UInt64(ptr[i])
            hash &*= 1099511628211
            i += strideStep
        }
        return hash
    }
}

private final class CoverPatchView: NSView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.contentsGravity = .resize
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setImage(_ image: CGImage) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.contents = image
        CATransaction.commit()
    }

    func setSolidColor(_ color: NSColor) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = nil
        layer?.backgroundColor = color.cgColor
        CATransaction.commit()
    }
}
