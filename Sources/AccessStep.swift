import SwiftUI

/// Setup step 2: file access (required) and Protection Override (optional), with live status.
struct AccessStep: View {
    @Bindable var model: AppModel
    var permissionsOnly = false
    let onBack: () -> Void
    let onContinue: () -> Void
    @State private var showsFolders = true

    var body: some View {
        VStack(spacing: 0) {
            SetupHeader(title: "Allow Access",
                        subtitle: "Disbar hides the Live Activity and menu bar icon by changing two protected macOS settings. Turn on Full Disk Access so it can.")
                .padding(.horizontal, 24)
            Form {
                Section {
                    LabeledContent {
                        accessControl
                    } label: {
                        FormRowLabel(title: "Full Disk Access", subtitle: "Required to change protected macOS settings.") {
                            IconTile("externaldrive.fill", color: .gray)
                        }
                    }
                    LabeledContent {
                        if model.protectionOverrideAllowed {
                            StatusDetail.allowed(true)
                        } else {
                            Button("Open Settings…") { SystemSettingsLinks.openProtectionOverride() }
                        }
                    } label: {
                        FormRowLabel(title: "System & App Protection Override",
                                     subtitle: "Optional. Lets Disbar check that the icon is gone.") {
                            IconTile("hand.raised.fill", color: .blue)
                        }
                    }
                } footer: {
                    DisclosureGroup(isExpanded: $showsFolders) {
                        VStack(alignment: .leading, spacing: 6) {
                            setting("Control Center's menu bar list", does: "Hides the menu bar icon.",
                                    path: FileAccess.controlCenterFolder)
                            setting("Accessibility settings", does: "Hides the Live Activity.",
                                    path: FileAccess.preferencesFolder + "/com.apple.universalaccess.plist")
                            Text("These belong to macOS, so it protects them. Full Disk Access is the only permission that lets another app change them; allowing just these folders isn't enough. Disbar uses it for nothing else, and nothing leaves your Mac.")
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.top, 2)
                    } label: {
                        // On macOS only the triangle toggles a DisclosureGroup; make the label toggle it too.
                        Button("Why Full Disk Access?") {
                            withAnimation { showsFolders.toggle() }
                        }
                        .buttonStyle(.plain)
                    }
                    .font(.subheadline)
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fitToContent()
            SetupFooter(step: permissionsOnly ? nil : .access,
                        waiting: model.hasAnyAccess ? nil : "Waiting for access…",
                        primary: permissionsOnly ? "Done" : "Continue",
                        // From the Permissions… menu item, Done always goes back to the main window.
                        primaryEnabled: permissionsOnly || model.hasAnyAccess,
                        onBack: permissionsOnly ? nil : onBack,
                        onPrimary: onContinue)
                .padding(.horizontal, 24)
        }
        .padding(.top, 8)
        .padding(.bottom, 20)
        .onAppear { showsFolders = model.access != .full }
        .onChange(of: model.access) { _, access in
            if access == .full { showsFolders = false }
        }
    }

    @ViewBuilder
    private var accessControl: some View {
        switch model.access {
        case .full: StatusDetail.allowed(true)
        case .partial:
            VStack(alignment: .trailing, spacing: 4) {
                StatusDetail.allowed(false, otherwise: "Incomplete")
                Button("Open Settings…") { SystemSettingsLinks.openFullDiskAccess() }
            }
        case .none: Button("Open Settings…") { SystemSettingsLinks.openFullDiskAccess() }
        }
    }

    private func setting(_ name: String, does: String, path: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(name)
                    .foregroundStyle(.primary)
                Text(does)
                    .foregroundStyle(.secondary)
            }
            Text(path)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }
}
