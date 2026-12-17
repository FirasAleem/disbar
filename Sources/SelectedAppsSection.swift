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
            .withAddRemoveBar(model.listedClients.isEmpty ? addRemoveBar : nil)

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
                .withAddRemoveBar(client.id == model.listedClients.last?.id ? addRemoveBar : nil)
            }
        } header: {
            Text("Selected Apps")
        } footer: {
            Text("Apps that are off here still show the Live Activity.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    /// The +/- bar along the bottom of the card, as in System Settings › Privacy & Security. SwiftUI
    /// has no control for it, and a row of its own can't be this short, so it hangs off the last row.
    private var addRemoveBar: some View {
        HStack(spacing: 0) {
            barButton("Add App", systemImage: "plus", action: model.addApp)
            Divider()
                .frame(height: 14)
            barButton("Remove App", systemImage: "minus") {
                guard let client = model.listedClients.first(where: { $0.id == selection }) else { return }
                model.remove(client)
                selection = nil
            }
            .disabled(selection == nil)
            Spacer()
        }
        .padding(.horizontal, 4)
        .frame(height: 23)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.fill.quaternary)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(.separator)
                .frame(height: 1)
        }
        // Clicks on the bar's empty space shouldn't select the row it hangs off.
        .contentShape(.rect)
        .onTapGesture {}
    }

    private func barButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: systemImage, action: action)
            .labelStyle(.iconOnly)
            .font(.system(size: 13, weight: .medium))
            .frame(width: 28, height: 24)
            .contentShape(.rect)
            .buttonStyle(.borderless)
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

private extension View {
    /// Puts `bar` under this row, reaching past the row's padding to the card's edges (macOS grouped
    /// Forms ignore listRowInsets). The row's own padding is 10 pt on each side.
    @ViewBuilder
    func withAddRemoveBar(_ bar: (some View)?) -> some View {
        if let bar {
            VStack(spacing: 0) {
                self
                bar
                    .padding(.top, 10)
                    .padding(.horizontal, -10)
                    .padding(.bottom, -10)
            }
        } else {
            self
        }
    }
}
