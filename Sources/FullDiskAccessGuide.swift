import AppKit
import SwiftUI

/// How to add Disbar to Full Disk Access on macOS 27.3 (issue #19), checked step by step against
/// System Settings. Keep it in step with docs/full-disk-access.md, which the README links to.
enum FullDiskAccessGuide {
    struct Step: Identifiable {
        let id: Int
        let action: String
        let detail: String
    }

    static let steps = [
        Step(id: 1, action: "Click **Full Disk Access** in Privacy & Security.",
             detail: "**Open Settings…** opens Privacy & Security. Full Disk Access is in its list of permissions."),
        Step(id: 2, action: "Click **+** below the list, choose **Disbar**, then click **Add**.",
             detail: "Disbar is in your Applications folder."),
        Step(id: 3, action: "Click **Bypass System Protections**.",
             detail: "Disbar needs Full Disk Access, so use this button rather than Choose Folders."),
        Step(id: 4, action: "Click **OK** next to each item, then **Turn On Full Disk Access**.",
             detail: "There are three OK buttons. The list covers everything Full Disk Access allows; Disbar changes only its two settings files, and nothing leaves your Mac."),
        Step(id: 5, action: "Enter your password and click **Modify Settings**.",
             detail: "Disbar notices within a few seconds and comes back to the front."),
    ]

    static let troubleshooting = "Disbar is listed but still waiting? Select it, click **−**, then add it again."
}

/// The numbered steps under the Full Disk Access row in setup, with a link to the floating guide.
struct FullDiskAccessSteps: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(FullDiskAccessGuide.steps) { step in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(step.id).")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Text(LocalizedStringKey(step.action))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button("Show me how") { FullDiskAccessGuidePanel.show() }
                .buttonStyle(.link)
                .padding(.top, 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 2)
    }
}

/// The guide in a small window that floats above System Settings: one step at a time, each with a
/// cropped screenshot of what to click (Assets/full-disk-access: macOS 27.3, Light and Dark).
struct FullDiskAccessGuideView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var index = 0
    private let steps = FullDiskAccessGuide.steps

    private var step: FullDiskAccessGuide.Step { steps[index] }
    private var isLast: Bool { index == steps.count - 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Step \(step.id) of \(steps.count)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(LocalizedStringKey(step.action))
                    .font(.title3.weight(.semibold))
                Text(LocalizedStringKey(step.detail))
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)

            screenshot
                .frame(maxWidth: .infinity)
                .frame(height: 300)

            Text(LocalizedStringKey(FullDiskAccessGuide.troubleshooting))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(isLast ? 1 : 0)
                .accessibilityHidden(!isLast)

            HStack {
                if index == 0 {
                    Button("Open Settings…") { SystemSettingsLinks.openFullDiskAccess() }
                }
                Spacer()
                Button("Back") { index -= 1 }
                    .disabled(index == 0)
                Button(isLast ? "Done" : "Next") {
                    if isLast { FullDiskAccessGuidePanel.close() } else { index += 1 }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
    }

    @ViewBuilder
    private var screenshot: some View {
        if let url = Bundle.main.url(forResource: "step\(step.id)-\(colorScheme == .dark ? "dark" : "light")",
                                     withExtension: "png", subdirectory: "full-disk-access"),
           let image = NSImage(contentsOf: url) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .accessibilityLabel("Screenshot of step \(step.id)")
        }
    }
}

@MainActor
enum FullDiskAccessGuidePanel {
    private static var panel: NSPanel?

    static func show() {
        if let panel {
            panel.orderFrontRegardless()
            return
        }
        let hosting = NSHostingController(rootView: FullDiskAccessGuideView())
        let panel = NSPanel(contentViewController: hosting)
        panel.styleMask = [.titled, .closable, .utilityWindow]
        panel.title = "Full Disk Access"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.setContentSize(hosting.view.fittingSize)
        // Top right of the screen, clear of System Settings, which opens near the center.
        if let screen = NSApp.keyWindow?.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            panel.setFrameTopLeftPoint(NSPoint(x: visible.maxX - panel.frame.width - 20, y: visible.maxY - 20))
        }
        self.panel = panel
        panel.orderFrontRegardless()
        SystemSettingsLinks.openFullDiskAccess()
    }

    static func close() {
        panel?.close()
        panel = nil
    }
}
