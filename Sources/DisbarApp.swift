import AppKit
import ApplicationServices
import Combine
import SwiftUI

enum LoginItemManager {
    private static let label = "com.stuible.Disbar"

    private static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func setEnabled(_ enabled: Bool) {
        if !enabled {
            try? FileManager.default.removeItem(at: plistURL)
            return
        }

        guard let execPath = Bundle.main.executablePath else { return }
        let dict: [String: Any] = [
            "Label": label,
            "ProgramArguments": [execPath, "--background"],
            "RunAtLoad": true,
            "KeepAlive": false
        ]

        let dir = plistURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0) {
            try? data.write(to: plistURL, options: .atomic)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let isBackgroundLaunch = CommandLine.arguments.contains("--background")

        if MenuBarCoverController.shared.isEnabled {
            MenuBarCoverController.shared.start()
        }

        if !isBackgroundLaunch {
            showSettingsWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettingsWindow()
        return true
    }

    func showSettingsWindow() {
        if let window = settingsWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let contentView = ContentView()
        let hosting = NSHostingController(rootView: contentView)
        let window = NSWindow(contentViewController: hosting)
        window.title = "Disbar"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.settingsWindow = window

        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        if !MenuBarCoverController.shared.isEnabled {
            NSApp.terminate(nil)
        }
    }
}

@main
struct DisbarMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

struct ContentView: View {
    @State private var clients: [DetectedClient] = []
    @State private var coverEnabled = MenuBarCoverController.shared.isEnabled
    @State private var coverStyle = MenuBarCoverController.shared.style
    @State private var pickedColor = Color(nsColor: MenuBarCoverController.shared.customColor)
    @State private var startAtLogin = LoginItemManager.isEnabled
    @State private var axTrusted = AXIsProcessTrusted()
    @State private var screenCaptureTrusted = CGPreflightScreenCaptureAccess()
    @State private var iconFrameText: String?

    private let trustPollTimer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    private var allLiveActivitiesHidden: Bool {
        !clients.isEmpty && clients.allSatisfy(\.isLiveActivityHidden)
    }

    private var hiddenCount: Int {
        clients.filter(\.isLiveActivityHidden).count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "menubar.rectangle")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Disbar")
                        .font(.headline)
                    Text("Hide macOS 27.3+ Protection Override Live Activity & Menu Bar Icon")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            // Option 1: Hide Live Activity immediately for all detected apps
            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: Binding(
                        get: { allLiveActivitiesHidden },
                        set: { toggleAllLiveActivities($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Hide Live Activity (All Detected Apps)")
                                .font(.body.weight(.medium))
                            Text("Immediately hides the Dynamic Island / Live Activity pill without admin prompts.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.switch)
                    .disabled(!ProtectionOverrideManager.isPrivateAPIAvailable || clients.isEmpty)

                    if !ProtectionOverrideManager.isPrivateAPIAvailable {
                        Text("Private Accessibility API unavailable on this macOS version.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    } else if clients.isEmpty {
                        Text("No Protection Override apps detected yet.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(hiddenCount) of \(clients.count) apps hidden: \(clients.map(\.displayName).joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .padding(4)
            }

            // Option 2: Cover Menu Bar Icon above the menu bar
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: Binding(
                        get: { coverEnabled },
                        set: { toggleCover($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Hide Fallback Menu Bar Icon")
                                .font(.body.weight(.medium))
                            Text("Renders what's underneath the menu bar directly over the icon (no Dock or menu bar presence).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.switch)

                    if !axTrusted {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text("Accessibility permission is needed to locate the icon.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Grant Access...") {
                                requestAccessibility()
                            }
                            .controlSize(.small)
                        }
                    } else {
                        HStack {
                            Picker("Mode", selection: Binding(
                                get: { coverStyle },
                                set: { newStyle in
                                    coverStyle = newStyle
                                    MenuBarCoverController.shared.style = newStyle
                                }
                            )) {
                                ForEach(CoverStyle.allCases) { style in
                                    Text(style.label).tag(style)
                                }
                            }
                            .pickerStyle(.menu)
                            .controlSize(.small)
                            .frame(maxWidth: 270)

                            Spacer()

                            Button("Move Icon Far Left") {
                                _ = MenuBarCoverController.shared.dragAgentIconToFarLeft()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                    refreshState()
                                }
                            }
                            .controlSize(.small)
                            .help("Command-drags the Protection Override icon to the furthest-left position so hiding it leaves no gap")
                        }

                        if coverStyle == .underneath && !screenCaptureTrusted {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                Text("Screen Recording permission is needed to capture what's underneath.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("Grant...") {
                                    CGRequestScreenCaptureAccess()
                                    if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ScreenCapture") {
                                        NSWorkspace.shared.open(url)
                                    }
                                }
                                .controlSize(.small)
                            }
                        }

                        if coverStyle == .customColor {
                            HStack(spacing: 8) {
                                ColorPicker("Color", selection: Binding(
                                    get: { pickedColor },
                                    set: { newVal in
                                        pickedColor = newVal
                                        MenuBarCoverController.shared.customColor = NSColor(newVal)
                                    }
                                ), supportsOpacity: false)
                                .labelsHidden()

                                Button("Pick from Menu Bar...") {
                                    MenuBarCoverController.shared.pickColorFromMenuBar { selected in
                                        if let selected {
                                            pickedColor = Color(nsColor: selected)
                                            coverStyle = .customColor
                                        }
                                    }
                                }
                                .controlSize(.small)

                                Spacer()
                            }
                        }

                        HStack {
                            Toggle("Start Invisibly at Login", isOn: Binding(
                                get: { startAtLogin },
                                set: { val in
                                    startAtLogin = val
                                    LoginItemManager.setEnabled(val)
                                }
                            ))
                            .controlSize(.small)

                            Spacer()

                            if let iconFrameText {
                                Text(iconFrameText)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
                .padding(4)
            }

            HStack {
                Text(coverEnabled
                     ? "Closing this window keeps Disbar active invisibly (re-open app anytime to change settings)."
                     : "Closing this window quits Disbar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    refreshState()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Refresh status")
            }
        }
        .padding(18)
        .frame(width: 470)
        .onAppear {
            refreshState()
        }
        .onReceive(trustPollTimer) { _ in
            let nowTrusted = AXIsProcessTrusted()
            let nowScreen = CGPreflightScreenCaptureAccess()
            if nowTrusted != axTrusted || nowScreen != screenCaptureTrusted {
                axTrusted = nowTrusted
                screenCaptureTrusted = nowScreen
                if nowTrusted && coverEnabled {
                    MenuBarCoverController.shared.start()
                }
                refreshState()
            }
        }
    }

    private func refreshState() {
        clients = ProtectionOverrideManager.detectedClients()
        axTrusted = AXIsProcessTrusted()
        screenCaptureTrusted = CGPreflightScreenCaptureAccess()
        coverEnabled = MenuBarCoverController.shared.isEnabled
        coverStyle = MenuBarCoverController.shared.style
        startAtLogin = LoginItemManager.isEnabled

        if axTrusted, let rect = MenuBarCoverController.shared.findAgentMenuBarItemQuartzFrame() {
            iconFrameText = "Icon at x:\(Int(rect.origin.x)) w:\(Int(rect.width))"
        } else {
            iconFrameText = axTrusted ? "Icon not currently shown" : nil
        }
    }

    private func toggleAllLiveActivities(_ hidden: Bool) {
        ProtectionOverrideManager.setLiveActivityHiddenForAllDetected(hidden)
        refreshState()
    }

    private func toggleCover(_ enabled: Bool) {
        if enabled && !AXIsProcessTrusted() {
            requestAccessibility()
        }
        coverEnabled = enabled
        MenuBarCoverController.shared.isEnabled = enabled
        if enabled && ProtectionOverrideManager.isPrivateAPIAvailable {
            ProtectionOverrideManager.setLiveActivityHiddenForAllDetected(true)
            if let bid = Bundle.main.bundleIdentifier {
                ProtectionOverrideManager.setLiveActivityHidden(true, forClient: bid)
            }
        }
        refreshState()
    }

    private func requestAccessibility() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            refreshState()
        }
    }
}
