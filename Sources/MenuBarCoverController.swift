import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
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
        var lastCapturedImage: CGImage?
    }

    private var overlaysByDisplay: [CGDirectDisplayID: DisplayOverlay] = [:]
    private var capturingDisplays: Set<CGDirectDisplayID> = []
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []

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

        timer?.invalidate()
        let t = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateOverlays()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        for obs in observers {
            NotificationCenter.default.removeObserver(obs)
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        observers.removeAll()
        hideAllPanels()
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

        let created = DisplayOverlay(panel: p, view: view, lastCapturedImage: nil)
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
            }
        })

        observers.append(wnc.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.updateOverlays()
            }
        })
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

        // Identify the screen where AXExtrasMenuBar reported the icon
        let activeScreen = screens.first { screen in
            let qTop = primaryHeight - screen.frame.maxY
            let qRect = CGRect(x: screen.frame.minX, y: qTop, width: screen.frame.width, height: screen.frame.height)
            return qRect.contains(CGPoint(x: axRect.midX, y: axRect.midY))
        } ?? NSScreen.main

        guard let activeScreen else {
            hideAllPanels()
            return
        }

        // Offset from the right edge of the active screen — macOS mirrors status items
        // at the same right-edge offset on every display that has a menu bar.
        let rightOffset = activeScreen.frame.maxX - axRect.maxX
        let activeInferredBarHeight = activeScreen.frame.maxY - activeScreen.visibleFrame.maxY
        let defaultBarHeight = activeInferredBarHeight >= 20 ? activeInferredBarHeight : max(axRect.height + axRect.origin.y * 2, 24)

        // Remove overlays for disconnected displays
        let currentDisplayIDs = Set(screens.compactMap { displayID(for: $0) })
        for (id, overlay) in overlaysByDisplay where !currentDisplayIDs.contains(id) {
            overlay.panel.orderOut(nil)
            overlaysByDisplay.removeValue(forKey: id)
        }

        // Keep the right edge inset so we never clip the adjacent icon's hover pill;
        // axRect (~36.5pt) already has ~7pt of empty margin on each side of the glyph.
        let insetRight: CGFloat = 5
        let coverWidth = max(16, ceil(axRect.width - insetRight))

        for screen in screens {
            guard let id = displayID(for: screen) else { continue }
            let overlay = getOrCreateOverlay(for: id)

            let screenInferredBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
            let barHeight = screenInferredBarHeight >= 20 ? screenInferredBarHeight : defaultBarHeight

            let iconXOnScreen = screen.frame.maxX - rightOffset - axRect.width
            let coverX = floor(iconXOnScreen)
            let coverCocoaY = screen.frame.maxY - barHeight
            let desiredFrame = NSRect(x: coverX, y: coverCocoaY, width: coverWidth, height: barHeight)

            if overlay.panel.frame != desiredFrame {
                overlay.panel.setFrame(desiredFrame, display: false)
            }

            switch style {
            case .underneath:
                if let img = overlay.lastCapturedImage {
                    overlay.view.configure(style: .underneath, image: img, color: customColor)
                }
                let localRect = CGRect(x: coverX - screen.frame.minX, y: 0, width: coverWidth, height: barHeight)
                captureUnderneath(for: id, screen: screen, localRect: localRect)

            case .customColor:
                overlay.view.configure(style: .customColor, image: nil, color: customColor)
            }

            if !overlay.panel.isVisible {
                overlay.panel.orderFrontRegardless()
            }
        }
    }

    /// Captures the exact pixels directly underneath the menu bar on a specific display
    /// by excluding MenuBarAgent, AXVisualSupportAgent, layer >= 24 windows, and our own overlays.
    private func captureUnderneath(for displayID: CGDirectDisplayID, screen: NSScreen, localRect: CGRect) {
        guard !capturingDisplays.contains(displayID) else { return }

        let scale = screen.backingScaleFactor
        let myPID = ProcessInfo.processInfo.processIdentifier

        capturingDisplays.insert(displayID)
        Task { [weak self] in
            defer {
                self?.capturingDisplays.remove(displayID)
            }
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let scDisplay = content.displays.first(where: { $0.displayID == displayID }) else { return }

                let excluded = content.windows.filter { win in
                    let bid = win.owningApplication?.bundleIdentifier ?? ""
                    let pid = win.owningApplication?.processID ?? 0
                    if pid == myPID { return true }
                    if bid == "com.apple.MenuBarAgent" { return true }
                    if bid == "com.apple.accessibility.AXVisualSupportAgent" { return true }
                    if win.windowLayer >= 24 { return true }
                    return false
                }

                let filter = SCContentFilter(display: scDisplay, excludingWindows: excluded)
                let cfg = SCStreamConfiguration()
                cfg.sourceRect = localRect
                cfg.width = max(1, Int(ceil(localRect.width * scale)))
                cfg.height = max(1, Int(ceil(localRect.height * scale)))
                cfg.showsCursor = false

                let img = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
                guard let self, var overlay = self.overlaysByDisplay[displayID] else { return }
                overlay.lastCapturedImage = img
                self.overlaysByDisplay[displayID] = overlay
                if self.style == .underneath {
                    overlay.view.configure(style: .underneath, image: img, color: self.customColor)
                }
            } catch {
                // Screen Recording permission not yet granted or capture failed
            }
        }
    }
}

private final class CoverPatchView: NSView {
    private let imageView = NSImageView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        imageView.imageScaling = .scaleAxesIndependently
        imageView.autoresizingMask = [.width, .height]
        imageView.frame = bounds
        addSubview(imageView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(style: CoverStyle, image: CGImage?, color: NSColor) {
        switch style {
        case .customColor:
            imageView.isHidden = true
            layer?.backgroundColor = color.cgColor

        case .underneath:
            if let image {
                imageView.image = NSImage(cgImage: image, size: bounds.size)
                imageView.isHidden = false
                layer?.backgroundColor = NSColor.clear.cgColor
            } else {
                imageView.isHidden = true
                layer?.backgroundColor = NSColor.clear.cgColor
            }
        }
    }
}
