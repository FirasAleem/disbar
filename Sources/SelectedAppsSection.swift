import AppKit
import SwiftUI

/// Hidden for Selected Apps (issue #15): one switch per app that uses Protection Override, like
/// System Settings › Privacy & Security › Accessibility. It's the window's last section, so the
/// whole Form scrolls instead of a nested list.
struct SelectedAppsSection: View {
    @Bindable var model: AppModel
    @State private var selection: String?

    var body: some View {
        Section {
            Toggle(isOn: $model.hideNewApps) {
                FormRowLabel(title: "New apps", subtitle: "Hide the Live Activity for apps Disbar hasn't seen yet.")
            }

            ForEach(model.listedClients) { client in
                Toggle(isOn: Binding(get: { client.isLiveActivityHidden },
                                     set: { model.setHidden($0, for: client) })) {
                    FormRowLabel(title: client.displayName, subtitle: Self.lastUsedText(client.lastUsed)) {
                        Image(nsImage: Self.icon(for: client))
                            .resizable()
                            .frame(width: 20, height: 20)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(.rect)
                .onTapGesture { selection = client.id }
                .listRowBackground(selection == client.id ? Color.accentColor.opacity(0.15) : nil)
            }

            HStack(spacing: 2) {
                Button("Add App", systemImage: "plus", action: model.addApp)
                Button("Remove App", systemImage: "minus") {
                    guard let client = model.listedClients.first(where: { $0.id == selection }) else { return }
                    model.remove(client)
                    selection = nil
                }
                .disabled(selection == nil)
                Spacer()
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
        } header: {
            Text("Selected Apps")
        } footer: {
            Text("Apps that are off here still show the Live Activity.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private static func icon(for client: DetectedClient) -> NSImage {
        let workspace = NSWorkspace.shared
        if let path = client.bundlePath { return workspace.icon(forFile: path) }
        if client.id.hasPrefix("/") { return workspace.icon(forFile: client.id) }
        if let url = workspace.urlForApplication(withBundleIdentifier: client.id) {
            return workspace.icon(forFile: url.path)
        }
        return workspace.icon(for: .application)
    }

    private static func lastUsedText(_ date: Date?) -> String? {
        guard let date else { return nil }
        if Date().timeIntervalSince(date) < 90 { return "Using Protection Override now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return "Last used \(formatter.localizedString(for: date, relativeTo: Date()))"
    }
}
