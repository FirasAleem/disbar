import SwiftUI

struct RootView: View {
    @State private var model = AppModel()
    // Reopened after macOS quit Disbar while it waited for Full Disk Access: go back to that step.
    @State private var showingSetup = !MenuBarHidingManager.shared.hasCompletedOnboarding || AccessRelauncher.isResuming
    @State private var permissionsOnly = MenuBarHidingManager.shared.hasCompletedOnboarding && AccessRelauncher.isResuming

    var body: some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .disbarShowSettings)) { _ in
                // Leave setup only once Disbar has access to at least one folder.
                if MenuBarHidingManager.shared.hasCompletedOnboarding || model.hasAnyAccess {
                    MenuBarHidingManager.shared.hasCompletedOnboarding = true
                    showingSetup = false
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .disbarWindowWillClose)) { _ in
                model.resetListOrder()
            }
            .onReceive(NotificationCenter.default.publisher(for: .disbarShowPermissions)) { _ in
                permissionsOnly = MenuBarHidingManager.shared.hasCompletedOnboarding
                showingSetup = true
            }
    }

    @ViewBuilder
    private var content: some View {
        if showingSetup {
            SetupView(model: model, permissionsOnly: permissionsOnly) {
                MenuBarHidingManager.shared.hasCompletedOnboarding = true
                showingSetup = false
            }
        } else {
            MainView(model: model)
        }
    }
}
