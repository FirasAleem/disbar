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
                        subtitle: "Disbar needs Full Disk Access to change two macOS settings. System Settings opens so you can turn it on.")
                .padding(.horizontal, 24)
            Form {
                Section {
                    LabeledContent {
                        accessControl
                    } label: {
                        FormRowLabel(title: "Full Disk Access", subtitle: "Required. Disbar only uses it to edit the settings below.") {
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
                            folder(FileAccess.controlCenterFolder, use: "Menu bar icon")
                            folder(FileAccess.preferencesFolder, use: "Live Activity")
                            Text("Disbar only changes macOS's own settings. Nothing leaves your Mac. macOS can't limit access to just these folders, so Full Disk Access is required.")
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.top, 2)
                    } label: {
                        // On macOS only the triangle toggles a DisclosureGroup; make the label toggle it too.
                        Button("What does Disbar edit?") {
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
                        primaryEnabled: model.hasAnyAccess,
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

    private func folder(_ path: String, use: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(path)
                .font(.system(.subheadline, design: .monospaced))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
            Text(use)
                .foregroundStyle(.secondary)
        }
    }
}
