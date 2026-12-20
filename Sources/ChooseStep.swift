import SwiftUI

/// Setup step 3: what to hide. Applied when Done is clicked.
struct ChooseStep: View {
    @Bindable var model: AppModel
    let onBack: () -> Void
    let onDone: () -> Void

    @State private var mode = LiveActivityMode.allApps
    @State private var showsMenuBarIcon = false
    @State private var openAtLogin = true

    var body: some View {
        VStack(spacing: 0) {
            SetupHeader(title: "Choose What to Hide", subtitle: "You can change these any time from the Disbar window.")
                .padding(.horizontal, 24)
            Form {
                Section("Live Activity") {
                    Picker("Live Activity", selection: $mode) {
                        option("Hide for all apps", "The Live Activity never appears. Recommended.")
                            .tag(LiveActivityMode.allApps)
                        option("Hide only for apps I choose",
                               "It still appears when any other app uses Protection Override.")
                            .tag(LiveActivityMode.selectedApps)
                    }
                    .pickerStyle(.radioGroup)
                    .labelsHidden()
                }
                Section {
                    Toggle(isOn: $showsMenuBarIcon) {
                        FormRowLabel(title: "Menu bar icon", subtitle: "Leave off to keep it hidden.") {
                            IconTile(.menuBarGlyph, color: .indigo)
                        }
                    }
                    Toggle(isOn: $openAtLogin) {
                        FormRowLabel(title: "Open at login", subtitle: "Keeps everything hidden after you restart.") {
                            IconTile("power", color: .gray)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fitToContent()
            SetupFooter(step: .choose, primary: "Done", onBack: onBack) {
                // Save the chosen mode before marking onboarding complete or starting background work,
                // so applyInBackground() never sees the default .allApps mode when .selectedApps was chosen.
                model.setOpenAtLogin(openAtLogin)
                model.setMode(mode)
                MenuBarHidingManager.shared.hasCompletedOnboarding = true
                model.setShowsMenuBarIcon(showsMenuBarIcon)
                onDone()
            }
            .padding(.horizontal, 24)
        }
        .padding(.top, 8)
        .padding(.bottom, 20)
    }

    private func option(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
