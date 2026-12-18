import AppKit
import SwiftUI

/// Hidden for Selected Apps (issue #15): one switch per app that uses Protection Override, like
/// System Settings › Privacy & Security › Accessibility. It's the window's last section, so the
/// whole Form scrolls instead of a nested list.
struct SelectedAppsSection: View {
    @Bindable var model: AppModel
    @State private var selection: String?
    /// With keyboard navigation on, moving to an app's switch selects its row, so the minus button
    /// works without a mouse.
    @FocusState private var focusedClient: String?

    var body: some View {
        let clients = model.listedClients
        Section {
            Toggle(isOn: $model.hideNewApps) {
                FormRowLabel(title: "New apps", subtitle: "Hide the Live Activity for apps Disbar hasn't seen yet.")
            }
            .withAddRemoveBar(clients.isEmpty ? addRemoveBar : nil)

            ForEach(clients) { client in
                Toggle(isOn: Binding(get: { client.isLiveActivityHidden },
                                     set: { model.setHidden($0, for: client) })) {
                    FormRowLabel(title: client.displayName, subtitle: Self.lastUsedText(client.lastUsed)) {
                        Image(nsImage: Self.icon(for: client))
                            .resizable()
                            .frame(width: 20, height: 20)
                            .accessibilityHidden(true)
                    }
                }
                .focused($focusedClient, equals: client.id)
                .contentShape(.rect)
                .onTapGesture { selection = client.id }
                .contextMenu {
                    Button("Remove from List") { remove(client) }
                }
                .accessibilityAddTraits(selection == client.id ? .isSelected : [])
                .accessibilityAction(named: "Remove from List") { remove(client) }
                // Grouped Forms ignore listRowBackground on macOS, so the highlight reaches past the
                // row's 10 pt padding itself. It's the unemphasized selection color, so text stays as is.
                .background {
                    if selection == client.id {
                        Color(nsColor: .unemphasizedSelectedContentBackgroundColor)
                            .padding(-10)
                    }
                }
                .withAddRemoveBar(client.id == clients.last?.id ? addRemoveBar : nil)
            }
        } header: {
            Text("Selected Apps")
        } footer: {
            Text("Apps that are off here still show the Live Activity.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .onChange(of: focusedClient) { _, id in
            if let id { selection = id }
        }
        // Without access, changes here couldn't be saved.
        .disabled(!model.preferencesAccess)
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
                remove(client)
            }
            .disabled(!model.listedClients.contains { $0.id == selection })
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

    private func remove(_ client: DetectedClient) {
        model.remove(client)
        if selection == client.id { selection = nil }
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

    private static let lastUsedFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter
    }()

    private static func lastUsedText(_ date: Date?) -> String? {
        guard let date else { return nil }
        if Date().timeIntervalSince(date) < 90 { return "Using Protection Override now" }
        return "Last used \(lastUsedFormatter.localizedString(for: date, relativeTo: Date()))"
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
