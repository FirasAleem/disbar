import SwiftUI

/// Setup step 2: access to two settings files (required, chosen in Open panels) and Protection Override (optional), with live status.
struct AccessStep: View {
    @Bindable var model: AppModel
    var permissionsOnly = false
    let onBack: () -> Void
    let onContinue: () -> Void
    @State private var showsFullDiskAccess = false

    var body: some View {
        VStack(spacing: 0) {
            SetupHeader(title: "Allow Access",
                        subtitle: "Disbar hides the Live Activity and menu bar icon by changing two macOS settings files. Click Allow… next to each, then click Allow in the window that opens. Disbar picks the right file for you.")
                .padding(.horizontal, 24)
            Form {
                Section {
                    LabeledContent {
                        control(granted: model.controlCenterAccess, location: .controlCenter)
                    } label: {
                        FormRowLabel(title: "Menu bar settings",
                                     subtitle: "Control Center’s “Preferences” folder, which lists the menu bar icons. Disbar marks the icon as hidden there.") {
                            IconTile(.menuBarGlyph, color: .indigo)
                        }
                    }
                    LabeledContent {
                        control(granted: model.preferencesAccess, location: .universalAccess)
                    } label: {
                        FormRowLabel(title: "Live Activity settings",
                                     subtitle: "com.apple.universalaccess.plist, macOS’s list of apps with a hidden Live Activity. Disbar adds apps to it.") {
                            IconTile("eye.slash.fill", color: .blue)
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
                            IconTile("hand.raised.fill", color: .gray)
                        }
                    }
                    if !model.protectionOverrideAllowed {
                        NumberedSteps([
                            "Click **Open Settings…**",
                            "Click **+** below the list, choose **Disbar**, then click **Add**.",
                            "Click **OK** next to each item, then **Allow System & App Protection Override**.",
                            "Enter your password if asked.",
                        ])
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Disbar changes nothing else in these files or anywhere else, and nothing leaves your Mac. You can remove access in System Settings › Privacy & Security.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if model.access != .full {
                            DisclosureGroup(isExpanded: $showsFullDiskAccess) {
                                VStack(alignment: .leading, spacing: 8) {
                                    NumberedSteps([
                                        "Click **Open Full Disk Access Settings…** below, then **Full Disk Access**.",
                                        "Click **+**, choose **Disbar**, then click **Add**.",
                                        "Click **Bypass System Protections**, then **OK** next to each item and **Turn On Full Disk Access**.",
                                        "Enter your password and click **Modify Settings**.",
                                    ])
                                    Button("Open Full Disk Access Settings…") { SystemSettingsLinks.openFullDiskAccess() }
                                }
                                .padding(.top, 2)
                            } label: {
                                // On macOS only the triangle toggles a DisclosureGroup; make the label toggle it too.
                                Button("Can’t select a file? Use Full Disk Access instead") {
                                    withAnimation { showsFullDiskAccess.toggle() }
                                }
                                .buttonStyle(.plain)
                            }
                        }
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
    }

    @ViewBuilder
    private func control(granted: Bool, location: FileAccess.Location) -> some View {
        if granted {
            StatusDetail.allowed(true)
        } else {
            Button("Allow…") { model.allowAccess([location]) }
        }
    }
}

/// Short numbered instructions shown under a row, in the subheadline style of the Form.
struct NumberedSteps: View {
    let steps: [String]
    init(_ steps: [String]) { self.steps = steps }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(index + 1).")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Text(LocalizedStringKey(step))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
